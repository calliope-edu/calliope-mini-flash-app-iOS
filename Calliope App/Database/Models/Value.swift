//
//  Value.swift
//  Calliope App
//
//  Created by itestra on 21.05.24.
//  Copyright © 2024 calliope. All rights reserved.
//

import CoreLocation
import Foundation
import GRDB
import os

struct Value: Codable, FetchableRecord, PersistableRecord {

    static let databaseTableName = "value"

    var id: Int64?
    var value: String
    var time: Double
    var lat: Double?
    var long: Double?
    var chartsId: Int64

    static func insertValue(value: String, coordinates: CLLocationCoordinate2D?, chartsId: Int64) {
        do {
            try DatabaseManager.shared.databaseQueue?.write { db in
                try Value(value: value, time: (Date().timeIntervalSinceReferenceDate * 100).rounded(toPlaces: 0), lat: coordinates?.latitude, long: coordinates?.longitude, chartsId: chartsId).insert(db)
            }
        } catch {
            Logger.data.error("Failed to insert value: \(error, privacy: .public)")
        }
        DatabaseManager.notifyChange()
    }

    static func fetchValuesBy(chartId: Int64?) -> [Value] {
        var retrievedValues: [Value] = []
        do {
            try DatabaseManager.shared.databaseQueue?.read { db in
                retrievedValues = try Value.fetchAll(db).filter({ value in
                    return value.chartsId == chartId
                })
            }
        } catch {
            Logger.data.error("Error fetching values from database: \(error, privacy: .public)")
        }
        return retrievedValues
    }
}

extension Value {
    // Define the table structure
    static func createTable(in db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.autoIncrementedPrimaryKey("id")
            t.column("value", .text).notNull()
            t.column("time", .text).notNull()
            t.column("chartsId", .text).notNull()
            t.foreignKey(["chartsId"], references: "charts", onDelete: .cascade)
        }
        Logger.data.debug("value table created")
    }

}
