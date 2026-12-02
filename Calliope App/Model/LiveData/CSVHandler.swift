//
//  CSVHandler.swift
//  Calliope App
//
//  Created by itestra on 28.06.24.
//  Copyright © 2024 calliope. All rights reserved.
//

import Foundation
import os

class CSVHandler {
    
    static func exportToCSVFile(contents: String, fileName: String, storage: DocumentStorage) {
        do {
            let fileURL = try storage.save(Data(contents.utf8), as: "\(fileName).csv", atomically: true)
            Logger.data.info("File saved: \(fileURL, privacy: .public)")
        } catch {
            Logger.data.error("Error writing to file: \(error, privacy: .public)")
        }
    }
    
    static func convertToCSVString(project: Int64?) -> String {
        guard let project else {
            fatalError()
        }
        var csvString = "timestep, value, axisName, sensor_type, latitude, longitude \n"
        for row in fetchDataFor(project: project) {
            csvString += "\(row.0), \(row.1), \(row.2), \(row.3), \(row.4.map { String($0) } ?? ""), \(row.5.map { String($0) } ?? "")\n"
        }
        return csvString
    }

    
    static func fetchDataFor(project: Int64) -> [(Double, Double, String, CalliopeService, Double?, Double?)]{
        var dataValues: [(Double, Double, String, CalliopeService, Double?, Double?)] = []
        for chart in Chart.fetchChartsBy(groupsId: project) {
            for value in Value.fetchValuesBy(chartId: chart.id) {
                for entry in DataParser.decode(data: value.value, service: chart.sensorType ?? .empty) {
                    dataValues.append((value.time, entry.value, entry.key, chart.sensorType ?? .empty, value.lat, value.long))
                }
            }
        }
        return dataValues
    }
    
    static func convertToCSVString(chartId: Int64, sensorType: CalliopeService?) -> String {
        let values = Value.fetchValuesBy(chartId: chartId)
        guard !values.isEmpty else { return "" }

        var allKeys: [String] = []
        for value in values {
            let decoded = DataParser.decode(data: value.value, service: sensorType ?? .empty)
            for key in decoded.keys where !allKeys.contains(key) { allKeys.append(key) }
        }
        allKeys.sort()

        let timeFmt = DateFormatter()
        timeFmt.dateFormat = "HH:mm:ss"
        let dateFmt = DateFormatter()
        dateFmt.dateFormat = "dd/MM/yy"

        var lines = ["date,time," + allKeys.joined(separator: ",")]
        for value in values {
            let date = Date(timeIntervalSinceReferenceDate: value.time / 100.0)
            let decoded = DataParser.decode(data: value.value, service: sensorType ?? .empty)
            let cols = allKeys.map { decoded[$0].map { String($0) } ?? "" }
            lines.append("\(dateFmt.string(from: date)),\(timeFmt.string(from: date)),\(cols.joined(separator: ","))")
        }
        
        return lines.joined(separator: "\n")
    }
    
}
