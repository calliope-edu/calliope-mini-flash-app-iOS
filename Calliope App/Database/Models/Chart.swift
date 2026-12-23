//
//  Chart.swift
//  Calliope App
//
//  Created by itestra on 07.06.24.
//  Copyright © 2024 calliope. All rights reserved.
//

import GRDB
import os

struct Chart: Codable, FetchableRecord, PersistableRecord,
    Identifiable, Hashable
{

    static let databaseTableName = "charts"

    var id: Int64?
    var sensorType: CalliopeService?
    var groupsId: Int64?

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(sensorType)
        hasher.combine(groupsId)
    }

    static func insertChart(sensorType: CalliopeService?, groupsId: Int64?)
        -> Chart?
    {
        var tmpChart: Chart? = nil
        do {
            try DatabaseManager.shared.databaseQueue?.write { db in
                let chart = Chart(sensorType: sensorType, groupsId: groupsId)
                tmpChart = try chart.inserted(db)
                tmpChart?.id = db.lastInsertedRowID
            }
        } catch {
            Logger.data.error("Failed to insert project: \(error, privacy: .public)")
        }
        DatabaseManager.notifyChange()
        return tmpChart
    }

    static func setSensorType(chart: Chart) {
        guard chart.sensorType != nil else {
            Logger.data.error("Tried to set sensor type, but no sensor type given.")
            return
        }
        do {
            try DatabaseManager.shared.databaseQueue?.write { db in
                try chart.update(db)
            }
        } catch {
            Logger.data.error("Error setting the sensor type of chart: \(error, privacy: .public)")
        }
    }

    static func fetchChartsBy(groupsId: Int64?) -> [Chart] {
        var retrievedCharts: [Chart] = []
        do {
            try DatabaseManager.shared.databaseQueue?.read { db in
                retrievedCharts = try Chart.fetchAll(db)
                retrievedCharts = retrievedCharts.filter({ chart in
                    return chart.groupsId == groupsId
                })
            }
        } catch {
            Logger.data.error("Error fetching charts data from database: \(error, privacy: .public)")
            return retrievedCharts
        }
        return retrievedCharts
    }

    static func deleteChart(id: Int64?) {
        do {
            try DatabaseManager.shared.databaseQueue?.write { db in
                try Chart.deleteOne(db, key: id)
                Logger.data.debug("Deleted chart with id \(id ?? nil ?? 0, privacy: .public)")
            }
        } catch {
            Logger.data.error("Error deleting chart: \(error, privacy: .public)")
        }
    }
}

extension Chart {
    // Define the table structure
    static func createTable(in db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.autoIncrementedPrimaryKey("id")
            t.column("sensorType", .any)
            t.column("groupsId", .double).notNull()
            t.foreignKey(["groupsId"], references: "groups", onDelete: .cascade)
        }
        Logger.data.debug("project table created")
    }
}
