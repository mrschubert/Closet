//
//  ContentView.swift
//  Closet
//
//  Created by 白鸽 on 2026/6/22.
//

import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\HosieryItem.brand), SortDescriptor(\HosieryItem.modelName)]) private var items: [HosieryItem]
    @State private var isShowingAddItem = false
    @State private var isShowingCSVImporter = false
    @State private var importedItemCount = 0
    @State private var isShowingImportResult = false

    private let backgroundColor = Color(red: 12.0 / 255.0, green: 12.0 / 255.0, blue: 13.0 / 255.0)
    private let brandColor = Color(red: 196.0 / 255.0, green: 146.0 / 255.0, blue: 61.0 / 255.0)
    private let cardColor = Color.white.opacity(0.08)

    private var groupedItems: [(brand: String, items: [HosieryItem])] {
        Dictionary(grouping: items) { item in
            item.brand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未标注品牌" : item.brand
        }
        .map { brand, items in
            (brand: brand, items: items.sorted { $0.modelName.localizedCompare($1.modelName) == .orderedAscending })
        }
        .sorted { $0.brand.localizedCompare($1.brand) == .orderedAscending }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                backgroundColor
                    .ignoresSafeArea()

                if groupedItems.isEmpty {
                    ContentUnavailableView(
                        "暂无库存",
                        systemImage: "archivebox",
                        description: Text("添加丝袜后会按品牌分组显示在这里。")
                    )
                    .foregroundStyle(.white.opacity(0.75))
                } else {
                    List {
                        ForEach(groupedItems, id: \.brand) { group in
                            Section {
                                ForEach(group.items) { item in
                                    NavigationLink {
                                        HosieryDetailView(item: item, backgroundColor: backgroundColor, brandColor: brandColor, cardColor: cardColor)
                                    } label: {
                                        HosieryItemCard(item: item, brandColor: brandColor, cardColor: cardColor)
                                    }
                                    .buttonStyle(.plain)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 20, bottom: 6, trailing: 20))
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(backgroundColor)
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) {
                                            deleteItem(item)
                                        } label: {
                                            Label("删除", systemImage: "trash")
                                        }
                                    }
                                }
                            } header: {
                                Text(group.brand)
                                    .font(.headline)
                                    .foregroundStyle(brandColor)
                                    .textCase(nil)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(brandColor.opacity(0.16), in: Capsule())
                                    .padding(.top, 12)
                                    .padding(.bottom, 6)
                            }
                            .listRowBackground(backgroundColor)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(backgroundColor)
                    .environment(\.defaultMinListRowHeight, 0)
                }
            }
            .navigationTitle("Closet")
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(backgroundColor, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("导入") {
                        isShowingCSVImporter = true
                    }
                    .foregroundStyle(brandColor)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingAddItem = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.headline)
                            .foregroundStyle(brandColor)
                    }
                    .accessibilityLabel("新增丝袜")
                }
            }
            .sheet(isPresented: $isShowingAddItem) {
                HosieryItemFormView(backgroundColor: backgroundColor, brandColor: brandColor, cardColor: cardColor)
            }
            .fileImporter(isPresented: $isShowingCSVImporter, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                importCSV(from: result)
            }
            .alert("导入完成", isPresented: $isShowingImportResult) {
                Button("好", role: .cancel) {}
            } message: {
                Text("成功导入 \(importedItemCount) 条数据")
            }
        }
        .preferredColorScheme(.dark)
    }

    private func deleteItem(_ item: HosieryItem) {
        modelContext.delete(item)
        try? modelContext.save()
    }

    private func importCSV(from result: Result<URL, Error>) {
        guard case let .success(url) = result else {
            return
        }

        let shouldStopAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if shouldStopAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }

        guard let csvContent = try? String(contentsOf: url, encoding: .utf8) else {
            return
        }

        let importedItems = parseHosieryItems(from: csvContent)
        importedItems.forEach { modelContext.insert($0) }
        try? modelContext.save()

        importedItemCount = importedItems.count
        isShowingImportResult = true
    }

    private func parseHosieryItems(from csvContent: String) -> [HosieryItem] {
        let rows = parseCSVRows(from: csvContent)

        return rows.dropFirst().map { row in
            let columns = paddedColumns(row, minimumCount: 10)
            let quantity = Int(columns[7].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 1

            return HosieryItem(
                brand: columns[0],
                modelName: columns[1],
                style: columns[2],
                crotchType: columns[3],
                sheen: columns[4],
                color: columns[5],
                size: columns[6],
                quantity: quantity,
                itemDescription: columns[8],
                notes: columns[9]
            )
        }
    }

    private func paddedColumns(_ row: [String], minimumCount: Int) -> [String] {
        let normalizedRow = row.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }

        if normalizedRow.count >= minimumCount {
            return Array(normalizedRow.prefix(minimumCount))
        }

        return normalizedRow + Array(repeating: "", count: minimumCount - normalizedRow.count)
    }

    private func parseCSVRows(from csvContent: String) -> [[String]] {
        let content = csvContent.hasPrefix("\u{FEFF}") ? String(csvContent.dropFirst()) : csvContent
        let lines = content
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        return lines.map { parseCSVLine($0) }
    }

    private func parseCSVLine(_ line: String) -> [String] {
        var columns: [String] = []
        var field = ""
        var isInsideQuotedField = false
        var index = line.startIndex

        while index < line.endIndex {
            let character = line[index]
            let nextIndex = line.index(after: index)

            if character == "\"" {
                if isInsideQuotedField, nextIndex < line.endIndex, line[nextIndex] == "\"" {
                    field.append("\"")
                    index = line.index(after: nextIndex)
                    continue
                }

                isInsideQuotedField.toggle()
            } else if character == ",", !isInsideQuotedField {
                columns.append(field)
                field = ""
            } else {
                field.append(character)
            }

            index = nextIndex
        }

        columns.append(field)
        return columns
    }
}

private struct HosieryItemFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let item: HosieryItem?
    let backgroundColor: Color
    let brandColor: Color
    let cardColor: Color

    @State private var brand = ""
    @State private var modelName = ""
    @State private var style = "连裤袜"
    @State private var crotchType = "T裆"
    @State private var sheen = "中光"
    @State private var color = ""
    @State private var size = ""
    @State private var quantity = 1
    @State private var itemDescription = ""
    @State private var notes = ""

    private let styles = ["连裤袜", "长筒袜", "吊带袜", "网袜"]
    private let crotchTypes = ["T裆", "无裆", "传统裆", "一线裆", "开裆", "无缝裆"]
    private let sheens = ["高光", "中光", "微光", "哑光", "亮光"]

    private var navigationTitle: String {
        item == nil ? "新增丝袜" : "编辑丝袜"
    }

    init(item: HosieryItem? = nil, backgroundColor: Color, brandColor: Color, cardColor: Color) {
        self.item = item
        self.backgroundColor = backgroundColor
        self.brandColor = brandColor
        self.cardColor = cardColor
        _brand = State(initialValue: item?.brand ?? "")
        _modelName = State(initialValue: item?.modelName ?? "")
        _style = State(initialValue: item?.style ?? "连裤袜")
        _crotchType = State(initialValue: item?.crotchType ?? "T裆")
        _sheen = State(initialValue: item?.sheen ?? "中光")
        _color = State(initialValue: item?.color ?? "")
        _size = State(initialValue: item?.size ?? "")
        _quantity = State(initialValue: item?.quantity ?? 1)
        _itemDescription = State(initialValue: item?.itemDescription ?? "")
        _notes = State(initialValue: item?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("品牌", text: $brand)
                    TextField("型号", text: $modelName)
                    TextField("颜色", text: $color)
                    TextField("尺码", text: $size)

                    Stepper("数量：\(quantity)", value: $quantity, in: 1...999)
                }
                .listRowBackground(cardColor)

                Section("分类") {
                    Picker("款式", selection: $style) {
                        ForEach(styles, id: \.self) { style in
                            Text(style).tag(style)
                        }
                    }

                    Picker("裆型", selection: $crotchType) {
                        ForEach(crotchTypes, id: \.self) { crotchType in
                            Text(crotchType).tag(crotchType)
                        }
                    }

                    Picker("光泽度", selection: $sheen) {
                        ForEach(sheens, id: \.self) { sheen in
                            Text(sheen).tag(sheen)
                        }
                    }
                }
                .listRowBackground(cardColor)

                Section("描述") {
                    TextEditor(text: $itemDescription)
                        .frame(minHeight: 90)
                }
                .listRowBackground(cardColor)

                Section("备注") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 90)
                }
                .listRowBackground(cardColor)
            }
            .scrollContentBackground(.hidden)
            .background(backgroundColor)
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(backgroundColor, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                    .foregroundStyle(.white.opacity(0.8))
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        saveItem()
                    }
                    .foregroundStyle(brandColor)
                }
            }
        }
        .tint(brandColor)
        .preferredColorScheme(.dark)
    }

    private func saveItem() {
        let trimmedBrand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedModelName = modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedColor = color.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSize = size.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDescription = itemDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if let item {
            item.brand = trimmedBrand
            item.modelName = trimmedModelName
            item.style = style
            item.crotchType = crotchType
            item.sheen = sheen
            item.color = trimmedColor
            item.size = trimmedSize
            item.quantity = quantity
            item.itemDescription = trimmedDescription
            item.notes = trimmedNotes
        } else {
            let newItem = HosieryItem(
                brand: trimmedBrand,
                modelName: trimmedModelName,
                style: style,
                crotchType: crotchType,
                sheen: sheen,
                color: trimmedColor,
                size: trimmedSize,
                quantity: quantity,
                itemDescription: trimmedDescription,
                notes: trimmedNotes
            )
            modelContext.insert(newItem)
        }

        try? modelContext.save()
        dismiss()
    }
}

private struct HosieryItemCard: View {
    let item: HosieryItem
    let brandColor: Color
    let cardColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.modelName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)

                Spacer()

                Text("x\(item.quantity)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(brandColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(brandColor.opacity(0.18), in: Capsule())
            }

            HStack(spacing: 10) {
                InventoryPill(text: item.color)
                InventoryPill(text: item.size)
            }
        }
        .padding(16)
        .background(cardColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.white.opacity(0.08), lineWidth: 1)
        }
    }
}

private struct HosieryDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Bindable var item: HosieryItem
    @State private var isShowingEditItem = false
    @State private var isShowingDeleteConfirmation = false

    let backgroundColor: Color
    let brandColor: Color
    let cardColor: Color

    private let gridColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var detailFields: [(title: String, value: String)] {
        [
            ("颜色", item.color),
            ("光泽度", item.sheen),
            ("款式", item.style),
            ("裆型", item.crotchType),
            ("尺码", item.size),
            ("数量", "\(item.quantity)")
        ]
    }

    private var itemDescription: String {
        item.itemDescription.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var notes: String {
        item.notes.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack {
            backgroundColor
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    informationGrid

                    if !itemDescription.isEmpty {
                        TextBlock(title: "描述", text: itemDescription, cardColor: cardColor)
                    }

                    if !notes.isEmpty {
                        TextBlock(title: "备注", text: notes, cardColor: cardColor)
                    }

                    Toggle("已穿过", isOn: $item.isWorn)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .tint(brandColor)
                        .padding(16)
                        .background(cardColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .onChange(of: item.isWorn) {
                            saveChanges()
                        }

                    ImageGallerySection(
                        title: "产品图",
                        imagesData: $item.productImagesData,
                        brandColor: brandColor,
                        cardColor: cardColor,
                        onSave: saveChanges
                    )
                    ImageGallerySection(
                        title: "实穿照",
                        imagesData: $item.wornImagesData,
                        brandColor: brandColor,
                        cardColor: cardColor,
                        onSave: saveChanges
                    )

                    Button(role: .destructive) {
                        isShowingDeleteConfirmation = true
                    } label: {
                        Text("删除此条目")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.red)
                    .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color.red.opacity(0.28), lineWidth: 1)
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle("详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") {
                    isShowingEditItem = true
                }
                .foregroundStyle(brandColor)
            }
        }
        .sheet(isPresented: $isShowingEditItem) {
            HosieryItemFormView(item: item, backgroundColor: backgroundColor, brandColor: brandColor, cardColor: cardColor)
        }
        .confirmationDialog("删除此条目？", isPresented: $isShowingDeleteConfirmation, titleVisibility: .visible) {
            Button("确认删除", role: .destructive) {
                deleteItem()
            }

            Button("取消", role: .cancel) {}
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.brand)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(brandColor)

            Text(item.modelName)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    private var informationGrid: some View {
        LazyVGrid(columns: gridColumns, spacing: 12) {
            ForEach(detailFields, id: \.title) { field in
                InfoTile(title: field.title, value: field.value, brandColor: brandColor, cardColor: cardColor)
            }
        }
    }

    private func deleteItem() {
        modelContext.delete(item)
        try? modelContext.save()
        dismiss()
    }

    private func saveChanges() {
        try? modelContext.save()
    }
}

private struct InfoTile: View {
    let title: String
    let value: String
    let brandColor: Color
    let cardColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(brandColor)

            Text(value)
                .font(.body.weight(.medium))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
        .padding(14)
        .background(cardColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(.white.opacity(0.08), lineWidth: 1)
        }
    }
}

private struct TextBlock: View {
    let title: String
    let text: String
    let cardColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)

            Text(text)
                .font(.body)
                .foregroundStyle(.white.opacity(0.78))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(cardColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct ImageGallerySection: View {
    let title: String
    @Binding var imagesData: [Data]
    let brandColor: Color
    let cardColor: Color
    let onSave: () -> Void

    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var imageIndexPendingDeletion: Int?
    @State private var isShowingDeleteConfirmation = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.white)

                Spacer()

                PhotosPicker(selection: $selectedItems, matching: .images) {
                    Image(systemName: "plus")
                        .font(.headline)
                        .foregroundStyle(brandColor)
                        .frame(width: 32, height: 32)
                        .background(brandColor.opacity(0.16), in: Circle())
                }
                .accessibilityLabel("添加\(title)")
            }

            if imagesData.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(.white.opacity(0.42))

                    Text("暂无\(title)")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.62))
                }
                .frame(maxWidth: .infinity, minHeight: 132)
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHGrid(rows: [GridItem(.fixed(128), spacing: 12)], spacing: 12) {
                        ForEach(Array(imagesData.enumerated()), id: \.offset) { index, imageData in
                            GalleryImage(data: imageData)
                                .onLongPressGesture {
                                    imageIndexPendingDeletion = index
                                    isShowingDeleteConfirmation = true
                                }
                        }
                    }
                    .frame(height: 128)
                }
            }
        }
        .padding(16)
        .background(cardColor, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(.white.opacity(0.08), lineWidth: 1)
        }
        .onChange(of: selectedItems) {
            Task {
                await appendSelectedImages()
            }
        }
        .confirmationDialog("删除这张图片？", isPresented: $isShowingDeleteConfirmation, titleVisibility: .visible) {
            Button("确认删除", role: .destructive) {
                deletePendingImage()
            }

            Button("取消", role: .cancel) {
                imageIndexPendingDeletion = nil
            }
        }
    }

    private func appendSelectedImages() async {
        var newImagesData: [Data] = []

        for item in selectedItems {
            if let data = try? await item.loadTransferable(type: Data.self) {
                newImagesData.append(data)
            }
        }

        guard !newImagesData.isEmpty else {
            selectedItems.removeAll()
            return
        }

        imagesData.append(contentsOf: newImagesData)
        selectedItems.removeAll()
        onSave()
    }

    private func deletePendingImage() {
        guard let index = imageIndexPendingDeletion, imagesData.indices.contains(index) else {
            return
        }

        imagesData.remove(at: index)
        imageIndexPendingDeletion = nil
        onSave()
    }
}

private struct GalleryImage: View {
    let data: Data

    var body: some View {
        if let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 128, height: 128)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(.white.opacity(0.1), lineWidth: 1)
                }
        } else {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.white.opacity(0.06))
                .frame(width: 128, height: 128)
                .overlay {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.white.opacity(0.5))
                }
        }
    }
}

private struct InventoryPill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.78))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.white.opacity(0.08), in: Capsule())
    }
}

#Preview {
    ContentView()
        .modelContainer(for: HosieryItem.self, inMemory: true)
}
