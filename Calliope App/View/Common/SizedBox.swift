//
//  SizedBox.swift
//  Calliope App
//
//  Created by Calliope on 21.12.26.
//  Copyright © 2026 calliope. All rights reserved.
//

import SwiftUI

struct SizedBox: View {
    let width: Double?
    let height: Double?

    init(width: Double? = nil, height: Double? = nil) {
        self.width = width
        self.height = height
    }

    var body: some View {
        Color.clear
            .frame(width: width ?? .infinity, height: height ?? .infinity)
    }
}
