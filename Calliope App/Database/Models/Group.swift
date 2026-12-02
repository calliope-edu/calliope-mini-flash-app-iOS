//
//  Project.swift
//  Calliope App
//
//  Created by itestra on 21.05.24.
//  Copyright © 2024 calliope. All rights reserved.
//

import GRDB
import os
struct Group: Codable, FetchableRecord, PersistableRecord {
    
    static let databaseTableName = "groups"
    
    var id: Int64?
    var projectsId: Int64?
    
    static func insertGroup(projectsId: Int64) -> Group? {
        
        var tempGroup: Group? = nil
        do {
            try DatabaseManager.shared.databaseQueue?.write { db in
                let group = Group(projectsId: projectsId)
                try group.insert(db)
                tempGroup = group
                tempGroup?.id = db.lastInsertedRowID
            }
        } catch {
            Logger.data.error("Failed to insert group: \(error, privacy: .public)")
        }
        DatabaseManager.notifyChange()
        return tempGroup
    }
    
    static func fetchGroupsBy(projectId: Int64) -> [Group] {
        var retrievedGroups: [Group] = []
        do {
            try DatabaseManager.shared.databaseQueue?.read { db in
                retrievedGroups = try Group.fetchAll(db)
                retrievedGroups = retrievedGroups.filter{ $0.projectsId != nil && $0.projectsId! == projectId}
            }
        } catch {
            Logger.data.error("Error fetching group from database: \(error, privacy: .public)")
        }
        return retrievedGroups
    }
    
    static func deleteGroup(groupId: Int64) {
        do {
            try DatabaseManager.shared.databaseQueue?.write { db in
                try Group.deleteOne(db, key:groupId)
                Logger.data.debug("Deleted group with id \(groupId, privacy: .public)")
            }
        } catch {
            Logger.data.error("Error deleting group from database: \(error, privacy: .public)")
        }
    }
}

extension Group {
    // Define the table structure
    static func createTable(in db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.autoIncrementedPrimaryKey("id")
            t.column("projectsId", .double).notNull()
            t.foreignKey(["projectsId"], references: "projects", onDelete: .cascade)
        }
        Logger.data.debug("group table created")
    }
}
