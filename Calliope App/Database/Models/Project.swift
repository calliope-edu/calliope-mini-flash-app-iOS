//
//  Project.swift
//  Calliope App
//
//  Created by itestra on 21.05.24.
//  Copyright © 2024 calliope. All rights reserved.
//

import GRDB
import os
struct Project: Codable, FetchableRecord, PersistableRecord, Identifiable {

    static let databaseTableName = "projects"

    var id: Int64?
    var name: String

    static func insertProject(name: String) -> Project? {
        var tempProject: Project? = nil
        do {
            try DatabaseManager.shared.databaseQueue?.write { db in
                let project = Project(name: name)
                try project.insert(db)
                tempProject = project
                tempProject?.id = db.lastInsertedRowID
            }
        } catch {
            Logger.data.error("Failed to insert project: \(error, privacy: .public)")
        }
        DatabaseManager.notifyChange()
        return tempProject
    }

    static func fetchProjects() -> [Project] {
        var retrievedProjects: [Project] = []
        do {
            try DatabaseManager.shared.databaseQueue?.read { db in
                retrievedProjects = try Project.fetchAll(db)
            }
        } catch {
            Logger.data.error("Error fetching project data from database: \(error, privacy: .public)")
        }
        return retrievedProjects
    }

    static func fetchProject(id: Int) -> Project? {
        var retrievedProjects: Project?
        do {
            try DatabaseManager.shared.databaseQueue?.read { db in
                retrievedProjects = try Project.fetchOne(db, key: id)
            }
        } catch {
            Logger.data.error("Error fetching project data from database: \(error, privacy: .public)")
        }
        return retrievedProjects
    }

    static func deleteProject(id: Int64?) {
        do {
            try DatabaseManager.shared.databaseQueue?.write { db in
                try Project.deleteOne(db, key: id)
                Logger.data.debug("Deleted project with id \(String(describing: id ?? nil), privacy: .public)")
            }
        } catch {
            Logger.data.error("Error deleting project: \(error, privacy: .public)")
        }
    }

    static func updateProject(project: Project) {
        do {
            try DatabaseManager.shared.databaseQueue?.write { db in
                try project.update(db)
            }
        } catch {
            Logger.data.error("Error updating project: \(error, privacy: .public)")
        }
    }
}

extension Project {
    // Define the table structure
    static func createTable(in db: Database) throws {
        try db.create(table: databaseTableName) { t in
            t.autoIncrementedPrimaryKey("id")
            t.column("name", .text).notNull()
        }
        Logger.data.debug("project table created")
    }
}
