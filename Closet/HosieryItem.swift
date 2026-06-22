//
//  HosieryItem.swift
//  Closet
//
//  Created by 白鸽 on 2026/6/22.
//

import Foundation
import SwiftData

@Model
final class HosieryItem {
    var brand: String
    var modelName: String
    var style: String
    var crotchType: String
    var sheen: String
    var color: String
    var size: String
    var quantity: Int
    var itemDescription: String
    var notes: String
    var isWorn: Bool
    var createdAt: Date
    @Attribute(.externalStorage) var productImagesData: [Data]
    @Attribute(.externalStorage) var wornImagesData: [Data]

    init(
        brand: String,
        modelName: String,
        style: String,
        crotchType: String,
        sheen: String,
        color: String,
        size: String,
        quantity: Int = 1,
        itemDescription: String,
        notes: String,
        isWorn: Bool = false,
        createdAt: Date = Date(),
        productImagesData: [Data] = [],
        wornImagesData: [Data] = []
    ) {
        self.brand = brand
        self.modelName = modelName
        self.style = style
        self.crotchType = crotchType
        self.sheen = sheen
        self.color = color
        self.size = size
        self.quantity = quantity
        self.itemDescription = itemDescription
        self.notes = notes
        self.isWorn = isWorn
        self.createdAt = createdAt
        self.productImagesData = productImagesData
        self.wornImagesData = wornImagesData
    }
}
