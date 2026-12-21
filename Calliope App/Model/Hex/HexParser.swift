import Foundation
import os

struct HexParser {
    
    // MARK: - Properties
    
    private var url: URL
    

    // MARK: - Initialization
    
    init(url: URL) {
        self.url = url
    }
    
    // MARK: - Hex Version Detection
    
    enum HexVersion: String, CaseIterable {
        case v3        = ":1000000000040020810A000015070000610A0000BA"
        case v3Shield     = ":100000000000022011E5010039E501003BE5010097"
        case v2        = ":020000040000FA"
        case universal = ":0400000A9900C0DEBB"
        case arcade    = ":100000000000022031640100596401005B640100BA"
        case invalid   = ""
    }


    /// Detects hex file version by examining the first two lines
    /// - Returns: Set of detected hex versions (v3, v2, universal, arcade, or invalid)
    func getHexVersion() -> Set<HexVersion> {
        let urlAccess = url.startAccessingSecurityScopedResource()
        guard let reader = StreamReader(path: url.path) else {
            return [.invalid]
        }
        
        defer {
            reader.close()
            if urlAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
        
        // Read first two lines to determine version
        let firstLine = reader.nextLine()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let secondLine = reader.nextLine()?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let relevantLines: Set<String> = [firstLine, secondLine]

        // Debug logging
        Logger.hex.debug("[HexParser] First line: \(firstLine.prefix(60), privacy: .public)")
        Logger.hex.debug("[HexParser] Second line: \(secondLine.prefix(60), privacy: .public)")

        // Check which versions match
        var detectedVersions = Set<HexVersion>()
        for version in HexVersion.allCases {
            if relevantLines.contains(version.rawValue) {
                detectedVersions.insert(version)
                Logger.hex.debug("[HexParser] Matched version: \(String(describing: version), privacy: .public)")
            }
        }

        if detectedVersions.isEmpty {
            Logger.hex.notice("[HexParser] No matching version found - returning .invalid")
        }

        return detectedVersions.isEmpty ? [.invalid] : detectedVersions
    }
    
    // MARK: - MakeCode Source

    // See https://github.com/microsoft/pxt/blob/master/pxtlib/cpp.ts#L135
    private static let makeCodeSourceMagic: [UInt8] = [0x41, 0x14, 0x0E, 0x2F, 0xB8, 0x2F, 0xA2, 0xBB]

    private struct MakeCodeSourceMeta: Decodable {
        let pxtTarget: String?
    }

    // Reads the target (e.g. "calliopemini") of the embedded MakeCode project like MakeCode's own import:
    // extractSource in https://github.com/microsoft/pxt/blob/master/pxtlib/cpp.ts#L135
    // pxtTarget stands in for the cloudId check of the "default" importer in https://github.com/microsoft/pxt/blob/master/webapp/src/app.tsx#L2366
    func makeCodeTarget() -> String? {
        let urlAccess = url.startAccessingSecurityScopedResource()
        guard let reader = StreamReader(path: url.path) else {
            return nil
        }

        defer {
            reader.close()
            if urlAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        // MakeCode only writes its source into full 16 byte data records (type 0x0E in universal hex files)
        func nextSourceRecord() -> [UInt8]? {
            while let line = reader.nextLine() {
                let record = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if record.hasPrefix(":10"),
                   let type = HexReader.type(of: record), type == 0x00 || type == 0x0E,
                   HexReader.validate(record, 16),
                   let data = HexReader.data(of: record, 16) {
                    return [UInt8](data)
                }
            }
            return nil
        }

        var metaLength = 0
        while metaLength == 0, let bytes = nextSourceRecord() {
            if Array(bytes.prefix(8)) == Self.makeCodeSourceMagic {
                metaLength = Int(bytes[8]) | Int(bytes[9]) << 8
            }
        }

        var meta = [UInt8]()
        while meta.count < metaLength, let bytes = nextSourceRecord() {
            meta += bytes.prefix(metaLength - meta.count)
        }

        guard metaLength > 0, meta.count == metaLength else {
            return nil
        }
        return (try? JSONDecoder().decode(MakeCodeSourceMeta.self, from: Data(meta)))?.pxtTarget
    }

    // MARK: - MicroPython Source

    // A MicroPython program is a main.py in the MicroPython filesystem, which MicroPython runs on boot:
    // https://github.com/bbcmicrobit/micropython/blob/359fd6bffd6d57bed3a11b1acb2ebb0f9f9494c8/source/microbit/main.cpp#L185-L189
    // The filesystem is made of 128 byte chunks; a file starts with 0xFE, the end offset, the name length and the name:
    // https://github.com/bbcmicrobit/micropython/blob/359fd6bffd6d57bed3a11b1acb2ebb0f9f9494c8/inc/microbit/filesystem.h#L67-L92
    // The filesystem starts on a flash page, so chunks start at multiples of 128. The Python editor reads files the same way:
    // https://github.com/microbit-foundation/microbit-fs/blob/c5889428745706412428e4179eec1ae4abdaff89/src/micropython-fs-builder.ts#L505-L530
    private static let microPythonChunkSize: UInt32 = 128
    private static let microPythonFileStart: UInt8 = 0xFE
    private static let microPythonMainFile = Data("main.py".utf8)

    // Whether the MicroPython filesystem in the hex contains a main.py, which the Python editor imports.
    // Open Roberta hex files for the Calliope mini 3 contain a main.py too, but they are not Universal Hex files and the Python editor's are.
    func hasMicroPythonProgram() -> Bool {
        var found = false
        parse { address, data, _, isUniversal in
            guard !found, isUniversal, address % Self.microPythonChunkSize == 0,
                  data.count >= 3 + Self.microPythonMainFile.count,
                  data[data.startIndex] == Self.microPythonFileStart,
                  data[data.startIndex + 2] == Self.microPythonMainFile.count else {
                return
            }
            found = data.dropFirst(3).prefix(Self.microPythonMainFile.count) == Self.microPythonMainFile
        }
        return found
    }

    // MARK: - Hex Parsing

    /// Parses hex file and calls handler for each data entry
    /// - Parameter handleDataEntry: Closure called for each data record with (address, data, dataType, isUniversal)
    func parse(handleDataEntry: (UInt32, Data, Int, Bool) -> ()) {
        let urlAccess = url.startAccessingSecurityScopedResource()
        guard let reader = StreamReader(path: url.path) else {
            return
        }

        defer {
            reader.close()
            if urlAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        var isUniversal: Bool = false
        var addressHi: UInt32 = 0
        var beginIndex = 0
        var endIndex = 0
        // 0 = undefined, 1 = V1/2, 2 = V3
        var dataType = 0

        while let line = reader.nextLine() {

            guard !line.isEmpty else {
                continue
            }

            // https://en.wikipedia.org/wiki/Intel_HEX
            // frame setup
            // idx      [0, 1-2,            3-6,        7-8,    9 - (end-2), (end-2) - end]
            // frame    [:, payload-length, address,    type,   payload,     checksum]
            // example  [:  10              b3f0        00      00208..,     E9]
            beginIndex = 0

            endIndex = beginIndex + 1 // begin 0 end 1
            guard line[beginIndex] == ":" else {
                return
            }
            beginIndex = endIndex

            endIndex = beginIndex + 2 // begin 1 end 3
            guard let length = UInt8(line[beginIndex..<endIndex], radix: 16) else {
                return
            }
            beginIndex = endIndex

            endIndex = beginIndex + 4 // begin 3 end 7
            guard let addressLo = UInt32(line[beginIndex..<endIndex], radix: 16) else {
                return
            }
            beginIndex = endIndex

            endIndex = beginIndex + 2 // begin 7 end 9
            guard let type = HexReader.type(of: line) else {
                return
            }
            beginIndex = endIndex

            endIndex = beginIndex + 2 * Int(length) // begin 9 end 9 + 2 * payload length
            let payload = line[beginIndex..<endIndex]
            beginIndex = endIndex

            switch (type) {
            case 0, 13: // Data
                let position = addressHi + addressLo
                guard let data = payload.toData(using: .hex) else {
                    return
                }
                guard data.count == Int(length) else {
                    return
                }
                handleDataEntry(position, data, dataType, isUniversal)
                break
            case 1: // EOF
                return
            case 2: // EXT SEGEMENT ADDRESS
                guard let segment = UInt32(payload, radix: 16) else {
                    return
                }
                addressHi = segment << 4
            case 3: // START SEGMENT ADDRESS
                break
            case 4: // EXT LINEAR ADDRESS
                guard let segment = UInt32(payload, radix: 16) else {
                    return
                }
                addressHi = segment << 16
            case 5: // START LINEAR ADDRESS
                break
            case 10: // Block Start Adress
                isUniversal = true
                let dataTypeField = line[9..<13]
                if dataTypeField == "9900" {
                    dataType = 1
                }
                if dataTypeField == "9903" {
                    dataType = 2
                }
                break
            case 12: // PADDED DATA
                break
            case 14: // CUSTOM DATA
                break
            default:
                break
            }
        }
    }

    /// Retrieves partial flashing information from hex file
    /// Delegates to PartialFlashManager for all partial flash functionality
    func retrievePartialFlashingInfo() -> (fileHash: Data, programHash: Data, partialFlashData: PartialFlashData)? {
        return PartialFlashManager.retrievePartialFlashingInfo(from: url)
    }
}

struct HexReader {

    static let MAGIC_START_NUMBER = "708E3B92C615A841C49866C975EE5197"
    static let MAGIC_END_NUMBER = "41140E2FB82FA2B"
    static let EOF_NUMBER = "00000001FF"

    static func readSegmentAddress(_ record: String) -> UInt16? {
        if let length = length(of: record), length == 2,
           validate(record, length),
           let data = data(of: record, length) {
            return UInt16(bigEndianData: data)
        } else {
            return nil
        }
    }

    static func readData(_ record: String) -> (address: UInt16, data: Data)? {
        if let length = length(of: record),
           validate(record, length),
           let address = address(of: record),
           let data = data(of: record, length) {
            return (address, data)
        } else {
            return nil
        }
    }

    static func validate(_ record: String, _ length: Int) -> Bool {
        return record.trimmingCharacters(in: .whitespacesAndNewlines).count == 9 + 2 * length + 2
    }

    static func type(of record: String) -> Int? {
        guard record.count >= 9 else {
            return nil
        }
        return Int(record[7..<9], radix: 16)
    }

    static func length(of record: String) -> Int? {
        guard record.count >= 3 else {
            return nil
        }
        return Int(record[1..<3], radix: 16)
    }

    static func address(of record: String) -> UInt16? {
        guard record.count >= 7 else {
            return nil
        }
        return UInt16(record[3..<7], radix: 16)
    }

    static func data(of record: String, _ length: Int) -> Data? {
        return record[9..<(9 + 2 * length)].toData(using: .hex)
    }

    static func isMagicStart(_ record: String) -> Bool {
        record.count >= 41 && record[9..<41] == MAGIC_START_NUMBER
    }

    static func isEndOfFileOrMagicEnd(_ record: String) -> Bool {
        return record.count >= 24 && record[9..<24] == MAGIC_END_NUMBER || record.contains("00000001FF")
    }
}
