//
//  Item.swift
//  Closet
//
//  Created by 白鸽 on 2026/6/22.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
