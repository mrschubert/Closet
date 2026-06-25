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

private extension Color {
    init(hex: String) {
        let trimmedHex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: trimmedHex).scanHexInt64(&value)

        let red = Double((value >> 16) & 0xFF) / 255.0
        let green = Double((value >> 8) & 0xFF) / 255.0
        let blue = Double(value & 0xFF) / 255.0

        self.init(red: red, green: green, blue: blue)
    }
}

private enum WornFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case unworn = "未穿"
    case worn = "已穿"

    var id: String { rawValue }
}

private struct HosieryModelGroup: Identifiable {
    let brand: String
    let modelName: String
    let items: [HosieryItem]

    var id: String {
        "\(brand)\u{0}\(modelName)"
    }

    var displayModelName: String {
        let trimmedModelName = modelName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedModelName.isEmpty ? "未标注型号" : trimmedModelName
    }

    var variantSummary: String {
        let colors = Array(Set(items.map { $0.color.trimmingCharacters(in: .whitespacesAndNewlines) }))
            .filter { !$0.isEmpty }
            .sorted { $0.localizedCompare($1) == .orderedAscending }

        let visibleColors = colors.prefix(4).joined(separator: " · ")
        let hiddenColorCount = colors.count - 4

        guard hiddenColorCount > 0 else {
            return visibleColors
        }

        return "\(visibleColors) +\(hiddenColorCount)"
    }

    var totalQuantity: Int {
        items.reduce(0) { $0 + $1.quantity }
    }

    var thumbnailImageData: Data? {
        items.lazy.compactMap { $0.wornImagesData.first }.first
            ?? items.lazy.compactMap { $0.productImagesData.first }.first
    }
}

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\HosieryItem.brand), SortDescriptor(\HosieryItem.modelName)]) private var items: [HosieryItem]
    @State private var isShowingAddItem = false
    @State private var isShowingCSVImporter = false
    @State private var importedItemCount = 0
    @State private var isShowingImportResult = false
    @State private var searchText = ""
    @State private var isShowingFilterSheet = false
    @State private var selectedBrandFilters: Set<String> = []
    @State private var selectedSheenFilters: Set<String> = []
    @State private var selectedCrotchTypeFilters: Set<String> = []
    @State private var wornFilter: WornFilter = .all

    private let backgroundColor = Color(red: 12.0 / 255.0, green: 12.0 / 255.0, blue: 13.0 / 255.0)
    private let brandColor = Color(red: 196.0 / 255.0, green: 146.0 / 255.0, blue: 61.0 / 255.0)
    private let cardColor = Color.white.opacity(0.08)

    private var brandOptions: [String] {
        uniqueSortedOptions(from: items.map { normalizedBrand($0.brand) })
    }

    private var sheenOptions: [String] {
        uniqueSortedOptions(from: items.map(\.sheen))
    }

    private var crotchTypeOptions: [String] {
        uniqueSortedOptions(from: items.map(\.crotchType))
    }

    private var hasActiveFilters: Bool {
        !selectedBrandFilters.isEmpty
            || !selectedSheenFilters.isEmpty
            || !selectedCrotchTypeFilters.isEmpty
            || wornFilter != .all
    }

    private var filteredItems: [HosieryItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)

        return items.filter { item in
            let matchesSearch = query.isEmpty
                || item.brand.localizedCaseInsensitiveContains(query)
                || item.modelName.localizedCaseInsensitiveContains(query)
                || item.color.localizedCaseInsensitiveContains(query)

            let matchesBrand = selectedBrandFilters.isEmpty
                || selectedBrandFilters.contains(normalizedBrand(item.brand))
            let matchesSheen = selectedSheenFilters.isEmpty
                || selectedSheenFilters.contains(item.sheen.trimmingCharacters(in: .whitespacesAndNewlines))
            let matchesCrotchType = selectedCrotchTypeFilters.isEmpty
                || selectedCrotchTypeFilters.contains(item.crotchType.trimmingCharacters(in: .whitespacesAndNewlines))
            let matchesWorn: Bool

            switch wornFilter {
            case .all:
                matchesWorn = true
            case .unworn:
                matchesWorn = !item.isWorn
            case .worn:
                matchesWorn = item.isWorn
            }

            return matchesSearch && matchesBrand && matchesSheen && matchesCrotchType && matchesWorn
        }
    }

    private var groupedItems: [(brand: String, items: [HosieryModelGroup])] {
        Dictionary(grouping: filteredItems) { item in
            item.brand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未标注品牌" : item.brand
        }
        .map { brand, visibleItems in
            (brand: brand, items: modelGroups(for: brand, visibleItems: visibleItems))
        }
        .sorted { compareBrands($0.brand, $1.brand) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if groupedItems.isEmpty {
                    ZStack {
                        backgroundColor
                            .ignoresSafeArea()

                        ContentUnavailableView(
                            "暂无库存",
                            systemImage: "archivebox",
                            description: Text("添加丝袜后会按品牌分组显示在这里。")
                        )
                        .foregroundStyle(.white.opacity(0.75))
                    }
                } else {
                    List {
                        ForEach(groupedItems, id: \.brand) { group in
                            Section {
                                ForEach(group.items, id: \.id) { item in
                                    HosieryRowCard(item: item)
                                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                                        .listRowBackground(Color.clear)
                                        .listRowSeparator(.hidden)
                                }
                            } header: {
                                Text(group.brand.uppercased())
                                    .font(.caption)
                                    .fontWeight(.semibold)
                                    .foregroundColor(Color(hex: "#C4923D"))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color(hex: "#C4923D").opacity(0.15))
                                    .clipShape(Capsule())
                                    .padding(.leading, 16)
                                    .padding(.top, 8)
                                    .textCase(nil)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(backgroundColor)
                    .environment(\.defaultMinListRowHeight, 0)
                }
            }
            .navigationTitle("Closet")
            .searchable(text: $searchText, prompt: "搜索品牌、型号或颜色")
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
                        isShowingFilterSheet = true
                    } label: {
                        Image(systemName: hasActiveFilters ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                            .font(.headline)
                            .foregroundStyle(brandColor)
                    }
                    .accessibilityLabel("筛选")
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
            .sheet(isPresented: $isShowingFilterSheet) {
                HosieryFilterView(
                    brandOptions: brandOptions,
                    sheenOptions: sheenOptions,
                    crotchTypeOptions: crotchTypeOptions,
                    initialSelectedBrands: selectedBrandFilters,
                    initialSelectedSheens: selectedSheenFilters,
                    initialSelectedCrotchTypes: selectedCrotchTypeFilters,
                    initialWornFilter: wornFilter,
                    backgroundColor: backgroundColor,
                    brandColor: brandColor,
                    cardColor: cardColor
                ) { brands, sheens, crotchTypes, worn in
                    selectedBrandFilters = brands
                    selectedSheenFilters = sheens
                    selectedCrotchTypeFilters = crotchTypes
                    wornFilter = worn
                }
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

    private func deleteItems(_ items: [HosieryItem]) {
        items.forEach { modelContext.delete($0) }
        try? modelContext.save()
    }

    private func normalizedBrand(_ brand: String) -> String {
        let trimmedBrand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedBrand.isEmpty ? "未标注品牌" : trimmedBrand
    }

    private func uniqueSortedOptions(from values: [String]) -> [String] {
        Array(Set(values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }))
            .sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    private func compareBrands(_ firstBrand: String, _ secondBrand: String) -> Bool {
        let firstCategory = brandSortCategory(firstBrand)
        let secondCategory = brandSortCategory(secondBrand)

        if firstCategory != secondCategory {
            return firstCategory < secondCategory
        }

        return firstBrand.localizedCaseInsensitiveCompare(secondBrand) == .orderedAscending
    }

    private func brandSortCategory(_ brand: String) -> Int {
        let trimmedBrand = brand.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedBrand.isEmpty || trimmedBrand == "未标注品牌" {
            return 2
        }

        guard let firstScalar = trimmedBrand.unicodeScalars.first else {
            return 2
        }

        let scalarValue = firstScalar.value
        let isEnglishLetter = (65...90).contains(scalarValue) || (97...122).contains(scalarValue)
        return isEnglishLetter ? 0 : 1
    }

    private func modelGroups(for brand: String, visibleItems: [HosieryItem]) -> [HosieryModelGroup] {
        let visibleItemsByModelName = Dictionary(grouping: visibleItems) { item in
            item.modelName
        }

        return visibleItemsByModelName
            .compactMap { _, groupedItems in
                guard let firstItem = groupedItems.first else {
                    return nil
                }

                return HosieryModelGroup(
                    brand: brand,
                    modelName: firstItem.modelName,
                    items: sortedModelItems(brand: brand, modelName: firstItem.modelName)
                )
            }
            .sorted { $0.displayModelName.localizedCompare($1.displayModelName) == .orderedAscending }
    }

    private func sortedModelItems(brand: String, modelName: String) -> [HosieryItem] {
        let matchingItems = items.filter { item in
            normalizedBrand(item.brand) == brand && item.modelName == modelName
        }

        return matchingItems.sorted { firstItem, secondItem in
            variantSortKey(for: firstItem).localizedCompare(variantSortKey(for: secondItem)) == .orderedAscending
        }
    }

    private func variantSortKey(for item: HosieryItem) -> String {
        "\(item.color) \(item.size)"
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

private struct HosieryFilterView: View {
    @Environment(\.dismiss) private var dismiss

    let brandOptions: [String]
    let sheenOptions: [String]
    let crotchTypeOptions: [String]
    let backgroundColor: Color
    let brandColor: Color
    let cardColor: Color
    let onApply: (Set<String>, Set<String>, Set<String>, WornFilter) -> Void

    @State private var selectedBrands: Set<String>
    @State private var selectedSheens: Set<String>
    @State private var selectedCrotchTypes: Set<String>
    @State private var wornFilter: WornFilter

    init(
        brandOptions: [String],
        sheenOptions: [String],
        crotchTypeOptions: [String],
        initialSelectedBrands: Set<String>,
        initialSelectedSheens: Set<String>,
        initialSelectedCrotchTypes: Set<String>,
        initialWornFilter: WornFilter,
        backgroundColor: Color,
        brandColor: Color,
        cardColor: Color,
        onApply: @escaping (Set<String>, Set<String>, Set<String>, WornFilter) -> Void
    ) {
        self.brandOptions = brandOptions
        self.sheenOptions = sheenOptions
        self.crotchTypeOptions = crotchTypeOptions
        self.backgroundColor = backgroundColor
        self.brandColor = brandColor
        self.cardColor = cardColor
        self.onApply = onApply
        _selectedBrands = State(initialValue: initialSelectedBrands)
        _selectedSheens = State(initialValue: initialSelectedSheens)
        _selectedCrotchTypes = State(initialValue: initialSelectedCrotchTypes)
        _wornFilter = State(initialValue: initialWornFilter)
    }

    var body: some View {
        NavigationStack {
            Form {
                filterSection(title: "品牌", options: brandOptions, selection: $selectedBrands)
                filterSection(title: "光泽度", options: sheenOptions, selection: $selectedSheens)
                filterSection(title: "裆型", options: crotchTypeOptions, selection: $selectedCrotchTypes)

                Section("是否已穿") {
                    Picker("是否已穿", selection: $wornFilter) {
                        ForEach(WornFilter.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                .listRowBackground(cardColor)
            }
            .scrollContentBackground(.hidden)
            .background(backgroundColor)
            .navigationTitle("筛选")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(backgroundColor, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 12) {
                    Button("重置") {
                        resetFilters()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(.white)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    Button("应用") {
                        onApply(selectedBrands, selectedSheens, selectedCrotchTypes, wornFilter)
                        dismiss()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(.black)
                    .background(brandColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .padding(16)
                .background(backgroundColor)
            }
        }
        .tint(brandColor)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func filterSection(title: String, options: [String], selection: Binding<Set<String>>) -> some View {
        Section(title) {
            if options.isEmpty {
                Text("暂无可选项")
                    .foregroundStyle(.white.opacity(0.5))
            } else {
                ForEach(options, id: \.self) { option in
                    Button {
                        toggle(option, in: selection)
                    } label: {
                        HStack {
                            Text(option)
                                .foregroundStyle(.white)

                            Spacer()

                            if selection.wrappedValue.contains(option) {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(brandColor)
                            }
                        }
                    }
                }
            }
        }
        .listRowBackground(cardColor)
    }

    private func toggle(_ option: String, in selection: Binding<Set<String>>) {
        if selection.wrappedValue.contains(option) {
            selection.wrappedValue.remove(option)
        } else {
            selection.wrappedValue.insert(option)
        }
    }

    private func resetFilters() {
        selectedBrands.removeAll()
        selectedSheens.removeAll()
        selectedCrotchTypes.removeAll()
        wornFilter = .all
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
    @State private var productImagesData: [Data] = []
    @State private var wornImagesData: [Data] = []
    @State private var selectedProductImageItems: [PhotosPickerItem] = []
    @State private var selectedWornImageItems: [PhotosPickerItem] = []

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
        _productImagesData = State(initialValue: item?.productImagesData ?? [])
        _wornImagesData = State(initialValue: item?.wornImagesData ?? [])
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

                ImageUploadEditorSection(
                    title: "官方图",
                    imagesData: $productImagesData,
                    selectedItems: $selectedProductImageItems,
                    brandColor: brandColor,
                    cardColor: cardColor
                )
                .listRowBackground(cardColor)

                ImageUploadEditorSection(
                    title: "上身效果",
                    imagesData: $wornImagesData,
                    selectedItems: $selectedWornImageItems,
                    brandColor: brandColor,
                    cardColor: cardColor
                )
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
            item.productImagesData = productImagesData
            item.wornImagesData = wornImagesData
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
                notes: trimmedNotes,
                productImagesData: productImagesData,
                wornImagesData: wornImagesData
            )
            modelContext.insert(newItem)
        }

        try? modelContext.save()
        dismiss()
    }
}

private struct ImageUploadEditorSection: View {
    let title: String
    @Binding var imagesData: [Data]
    @Binding var selectedItems: [PhotosPickerItem]
    let brandColor: Color
    let cardColor: Color

    var body: some View {
        Section(title) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(imagesData.enumerated()), id: \.offset) { index, imageData in
                        Button {
                            imagesData.remove(at: index)
                        } label: {
                            EditableImageThumbnail(data: imageData)
                        }
                        .buttonStyle(.plain)
                    }

                    PhotosPicker(selection: $selectedItems, matching: .images) {
                        VStack(spacing: 8) {
                            Image(systemName: "plus")
                                .font(.title3.weight(.semibold))
                            Text("添加")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(brandColor)
                        .frame(width: 96, height: 96)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .onChange(of: selectedItems) {
            Task {
                await appendSelectedImages()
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

        if !newImagesData.isEmpty {
            imagesData.append(contentsOf: newImagesData)
        }

        selectedItems.removeAll()
    }
}

private struct EditableImageThumbnail: View {
    let data: Data

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 96, height: 96)
                    .clipped()
            } else {
                Color.white.opacity(0.08)
                    .frame(width: 96, height: 96)
            }

            Image(systemName: "xmark.circle.fill")
                .font(.headline)
                .foregroundStyle(.white, .black.opacity(0.65))
                .padding(6)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct HosieryRowCard: View {
    let item: HosieryModelGroup

    private let backgroundColor = Color(red: 12.0 / 255.0, green: 12.0 / 255.0, blue: 13.0 / 255.0)
    private let brandColor = Color(hex: "#C4923D")
    private let cardColor = Color.white.opacity(0.08)

    var body: some View {
        NavigationLink {
            HosieryModelDetailView(modelGroup: item, backgroundColor: backgroundColor, brandColor: brandColor, cardColor: cardColor)
        } label: {
            ZStack(alignment: .bottomLeading) {
                cardBackground

                if item.thumbnailImageData != nil {
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.65)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.displayModelName)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(item.variantSummary.isEmpty ? "暂无变体信息" : item.variantSummary)
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.72))
                        .lineLimit(1)
                }
                .padding(14)

                VStack {
                    HStack {
                        Spacer()

                        Text("x\(item.totalQuantity)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(brandColor)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.45), in: Capsule())
                    }

                    Spacer()
                }
                .padding(12)
            }
            .frame(maxWidth: .infinity, minHeight: 100, maxHeight: 100)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(.white.opacity(0.08), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var cardBackground: some View {
        if let imageData = item.thumbnailImageData, let image = UIImage(data: imageData) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        } else {
            Color(hex: "#1C1C1E")
        }
    }
}

private struct HosieryModelDetailView: View {
    let modelGroup: HosieryModelGroup
    let backgroundColor: Color
    let brandColor: Color
    let cardColor: Color

    private let colorGridColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ZStack {
            backgroundColor
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header

                    LazyVStack(alignment: .leading, spacing: 22) {
                        ForEach(styleGroups) { styleGroup in
                            VStack(alignment: .leading, spacing: 12) {
                                Text(styleGroup.style)
                                    .font(.headline)
                                    .foregroundStyle(brandColor)

                                LazyVGrid(columns: colorGridColumns, spacing: 12) {
                                    ForEach(styleGroup.colorGroups) { colorGroup in
                                        NavigationLink {
                                            ColorDetailView(colorGroup: colorGroup, backgroundColor: backgroundColor, brandColor: brandColor, cardColor: cardColor)
                                        } label: {
                                            HosieryColorTile(colorGroup: colorGroup, brandColor: brandColor, cardColor: cardColor)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
        .navigationTitle("型号详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(modelGroup.brand.uppercased())
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(brandColor)

            Text(modelGroup.displayModelName)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)

            Text("总件数 \(modelGroup.totalQuantity)")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.68))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    private var styleGroups: [HosieryStyleGroup] {
        let groupedByStyle = Dictionary(grouping: modelGroup.items) { item in
            normalizedStyle(item.style)
        }

        return groupedByStyle
            .map { style, items in
                HosieryStyleGroup(style: style, colorGroups: colorGroups(for: style, items: items))
            }
            .sorted { $0.style.localizedCompare($1.style) == .orderedAscending }
    }

    private func colorGroups(for style: String, items: [HosieryItem]) -> [HosieryColorGroup] {
        let groupedByColor = Dictionary(grouping: items) { item in
            normalizedColor(item.color)
        }

        return groupedByColor
            .map { color, items in
                HosieryColorGroup(style: style, color: color, items: items.sorted { $0.size.localizedCompare($1.size) == .orderedAscending })
            }
            .sorted { $0.color.localizedCompare($1.color) == .orderedAscending }
    }

    private func normalizedStyle(_ style: String) -> String {
        let trimmedStyle = style.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedStyle.isEmpty ? "未标注款式" : trimmedStyle
    }

    private func normalizedColor(_ color: String) -> String {
        let trimmedColor = color.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedColor.isEmpty ? "未标注颜色" : trimmedColor
    }
}

private struct HosieryStyleGroup: Identifiable {
    let style: String
    let colorGroups: [HosieryColorGroup]

    var id: String { style }
}

private struct HosieryColorGroup: Identifiable {
    let style: String
    let color: String
    let items: [HosieryItem]

    var id: String {
        "\(style)\u{0}\(color)"
    }

    var totalQuantity: Int {
        items.reduce(0) { $0 + $1.quantity }
    }

    var firstProductImageData: Data? {
        items.lazy.compactMap { $0.productImagesData.first }.first
    }

    var firstDisplayImageData: Data? {
        items.lazy.compactMap { $0.wornImagesData.first }.first
            ?? firstProductImageData
    }

    var productImagesData: [Data] {
        items.flatMap(\.productImagesData)
    }

    var wornImagesData: [Data] {
        items.flatMap(\.wornImagesData)
    }

    var representativeItem: HosieryItem? {
        items.first
    }

    var sizeGroups: [HosierySizeGroup] {
        Dictionary(grouping: items) { item in
            let trimmedSize = item.size.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmedSize.isEmpty ? "未标注尺码" : trimmedSize
        }
        .map { size, items in
            HosierySizeGroup(size: size, items: items)
        }
        .sorted { $0.size.localizedCompare($1.size) == .orderedAscending }
    }
}

private struct HosierySizeGroup: Identifiable {
    let size: String
    let items: [HosieryItem]

    var id: String { size }

    var totalQuantity: Int {
        items.reduce(0) { $0 + $1.quantity }
    }
}

private struct HosieryColorTile: View {
    let colorGroup: HosieryColorGroup
    let brandColor: Color
    let cardColor: Color

    var body: some View {
        ZStack(alignment: .bottom) {
            tileBackground

            LinearGradient(
                colors: [.black.opacity(0.6), .clear],
                startPoint: .bottom,
                endPoint: .top
            )
            .frame(height: 58)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .leading) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(colorGroup.color)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text("x\(colorGroup.totalQuantity)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(brandColor)
                }
                .padding(.horizontal, 12)
            }
        }
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.white.opacity(0.08), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var tileBackground: some View {
        if let imageData = colorGroup.firstDisplayImageData, let image = UIImage(data: imageData) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        } else {
            ZStack {
                Color.white.opacity(0.08)

                Text(colorGroup.color)
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.68))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(12)
            }
        }
    }
}

private struct ColorDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var itemToEdit: HosieryItem?
    @State private var isEditingInventory = false
    @State private var isShowingAddSize = false
    @State private var selectedAttributeTags: Set<String> = []

    let colorGroup: HosieryColorGroup
    let backgroundColor: Color
    let brandColor: Color
    let cardColor: Color

    var body: some View {
        ZStack {
            backgroundColor
                .ignoresSafeArea()

            GeometryReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        basicInfo
                        officialImages(width: proxy.size.width)

                        wornImagesSection(width: proxy.size.width)

                        inventorySection
                    }
                    .padding(.bottom, 24)
                }
            }
        }
        .navigationTitle(colorGroup.color)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(backgroundColor, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(.white.opacity(0.12), in: Circle())
                }
                .accessibilityLabel("返回")
            }

            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") {
                    itemToEdit = colorGroup.representativeItem
                }
                .foregroundStyle(brandColor)
                .disabled(colorGroup.representativeItem == nil)
            }
        }
        .sheet(item: $itemToEdit) { item in
            HosieryItemFormView(item: item, backgroundColor: backgroundColor, brandColor: brandColor, cardColor: cardColor)
        }
        .sheet(isPresented: $isShowingAddSize) {
            AddSizeInventoryView(
                sizeOptions: sizeOptions,
                backgroundColor: backgroundColor,
                brandColor: brandColor,
                cardColor: cardColor
            ) { size, quantity in
                addSize(size: size, quantity: quantity)
            }
        }
    }

    @ViewBuilder
    private func officialImages(width: CGFloat) -> some View {
        let imagesData = colorGroup.productImagesData

        if !imagesData.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("官方图")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(imagesData.enumerated()), id: \.offset) { _, imageData in
                            DetailImage(data: imageData)
                                .frame(width: width * 0.55, height: width * 0.55 * 4.0 / 3.0)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
    }

    private var basicInfo: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let item = colorGroup.representativeItem {
                Text(item.brand.uppercased())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(brandColor)

                Text(item.modelName)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                Text(colorGroup.color)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)

                let description = item.itemDescription.trimmingCharacters(in: .whitespacesAndNewlines)
                if !description.isEmpty {
                    Text(description)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(2)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], alignment: .leading, spacing: 6) {
                    ForEach(attributeTags(for: item), id: \.key) { tag in
                        DetailPill(
                            title: tag.title,
                            value: tag.value,
                            isSelected: selectedAttributeTags.contains(tag.key),
                            brandColor: brandColor
                        ) {
                            toggleAttributeTag(tag)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private var inventorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("库存")
                    .font(.headline)
                    .foregroundStyle(.white)

                Spacer()

                if !isEditingInventory {
                    Button("编辑库存") {
                        isEditingInventory = true
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(brandColor)
                }
            }

            VStack(spacing: 10) {
                ForEach(colorGroup.sizeGroups) { sizeGroup in
                    if isEditingInventory {
                        HosieryQuantityEditRow(
                            sizeGroup: sizeGroup,
                            brandColor: brandColor,
                            cardColor: cardColor,
                            onDecrement: { decrement(sizeGroup) },
                            onIncrement: { increment(sizeGroup) }
                        )
                    } else {
                        HosieryQuantitySummaryRow(sizeGroup: sizeGroup, cardColor: cardColor)
                    }
                }

                if isEditingInventory {
                    Button {
                        isShowingAddSize = true
                    } label: {
                        HStack {
                            Image(systemName: "plus")
                            Text("添加尺码")
                            Spacer()
                        }
                        .font(.body.weight(.semibold))
                        .foregroundStyle(brandColor)
                        .padding(16)
                        .background(cardColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button("完成") {
                        isEditingInventory = false
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(.black)
                    .background(brandColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func wornImagesSection(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !colorGroup.wornImagesData.isEmpty {
                Text("上身效果")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 20)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(colorGroup.wornImagesData.enumerated()), id: \.offset) { _, imageData in
                            DetailImage(data: imageData)
                                .frame(width: width * 0.55, height: width * 0.55 * 4.0 / 3.0)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
    }

    private func increment(_ sizeGroup: HosierySizeGroup) {
        guard let item = sizeGroup.items.first else {
            return
        }

        item.quantity += 1
        try? modelContext.save()
    }

    private func decrement(_ sizeGroup: HosierySizeGroup) {
        guard let item = sizeGroup.items.first(where: { $0.quantity > 0 }) else {
            return
        }

        item.quantity -= 1
        try? modelContext.save()
    }

    private var sizeOptions: [String] {
        let commonSizes = ["S", "M", "L", "XL", "2", "3/M", "4/L"]
        let existingSizes = colorGroup.sizeGroups.map(\.size)
        return Array(Set(commonSizes + existingSizes))
            .sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    private func addSize(size: String, quantity: Int) {
        guard let item = colorGroup.representativeItem else {
            return
        }

        let newItem = HosieryItem(
            brand: item.brand,
            modelName: item.modelName,
            style: item.style,
            crotchType: item.crotchType,
            sheen: item.sheen,
            color: item.color,
            size: size,
            quantity: max(quantity, 0),
            itemDescription: item.itemDescription,
            notes: item.notes
        )

        modelContext.insert(newItem)
        try? modelContext.save()
    }

    private func attributeTags(for item: HosieryItem) -> [(key: String, title: String, value: String)] {
        [
            ("style:\(item.style)", "款式", item.style),
            ("sheen:\(item.sheen)", "光泽度", item.sheen),
            ("crotchType:\(item.crotchType)", "裆型", item.crotchType)
        ]
        .filter { !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private func toggleAttributeTag(_ tag: (key: String, title: String, value: String)) {
        if selectedAttributeTags.contains(tag.key) {
            selectedAttributeTags.remove(tag.key)
        } else {
            selectedAttributeTags.insert(tag.key)
        }

        sendFilter(attribute: tag.title, value: tag.value)
    }

    private func sendFilter(attribute: String, value: String) {
        print("sendFilter \(attribute): \(value)")
    }

}

private struct DetailPill: View {
    let title: String
    let value: String
    let isSelected: Bool
    let brandColor: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isSelected ? brandColor : .white.opacity(0.72))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(isSelected ? brandColor : .clear, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title)：\(value)")
    }
}

private struct AddImagePlaceholder: View {
    let title: String
    let brandColor: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(style: StrokeStyle(lineWidth: 1, dash: [6, 5]))
            .foregroundStyle(.white.opacity(0.28))
            .frame(maxWidth: .infinity, minHeight: 140)
            .overlay {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(brandColor)
            }
    }
}

private struct AddImageTile: View {
    let brandColor: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .stroke(style: StrokeStyle(lineWidth: 1, dash: [6, 5]))
            .foregroundStyle(.white.opacity(0.28))
            .overlay {
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(brandColor)
            }
    }
}

private struct DetailImage: View {
    let data: Data

    var body: some View {
        if let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .clipped()
        } else {
            Rectangle()
                .fill(.white.opacity(0.08))
                .overlay {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.white.opacity(0.48))
                }
        }
    }
}

private struct DetailFitImage: View {
    let data: Data

    var body: some View {
        if let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
        } else {
            Rectangle()
                .fill(.white.opacity(0.08))
                .frame(height: 160)
                .overlay {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.white.opacity(0.48))
                }
        }
    }
}

private struct HosieryQuantitySummaryRow: View {
    let sizeGroup: HosierySizeGroup
    let cardColor: Color

    var body: some View {
        Text("\(sizeGroup.size) · \(sizeGroup.totalQuantity)")
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(cardColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(.white.opacity(0.08), lineWidth: 1)
            }
    }
}

private struct HosieryQuantityEditRow: View {
    let sizeGroup: HosierySizeGroup
    let brandColor: Color
    let cardColor: Color
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Text(sizeGroup.size)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onDecrement) {
                Image(systemName: "minus")
                    .font(.headline)
                    .frame(width: 38, height: 38)
                    .background(.white.opacity(0.1), in: Circle())
            }
            .foregroundStyle(.white)
            .disabled(sizeGroup.totalQuantity <= 0)

            Text("\(sizeGroup.totalQuantity)")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 48)

            Button(action: onIncrement) {
                Image(systemName: "plus")
                    .font(.headline)
                    .frame(width: 38, height: 38)
                    .background(brandColor.opacity(0.18), in: Circle())
            }
            .foregroundStyle(brandColor)
        }
        .padding(16)
        .background(cardColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.white.opacity(0.08), lineWidth: 1)
        }
    }
}

private struct AddSizeInventoryView: View {
    @Environment(\.dismiss) private var dismiss

    let sizeOptions: [String]
    let backgroundColor: Color
    let brandColor: Color
    let cardColor: Color
    let onAdd: (String, Int) -> Void

    @State private var selectedSize: String
    @State private var quantity = 1

    init(
        sizeOptions: [String],
        backgroundColor: Color,
        brandColor: Color,
        cardColor: Color,
        onAdd: @escaping (String, Int) -> Void
    ) {
        self.sizeOptions = sizeOptions
        self.backgroundColor = backgroundColor
        self.brandColor = brandColor
        self.cardColor = cardColor
        self.onAdd = onAdd
        _selectedSize = State(initialValue: sizeOptions.first ?? "M")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("尺码") {
                    Picker("尺码", selection: $selectedSize) {
                        ForEach(sizeOptions, id: \.self) { size in
                            Text(size).tag(size)
                        }
                    }
                }
                .listRowBackground(cardColor)

                Section("数量") {
                    TextField("数量", value: $quantity, format: .number)
                        .keyboardType(.numberPad)
                }
                .listRowBackground(cardColor)
            }
            .scrollContentBackground(.hidden)
            .background(backgroundColor)
            .navigationTitle("添加尺码")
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
                    Button("添加") {
                        onAdd(selectedSize, max(quantity, 0))
                        dismiss()
                    }
                    .foregroundStyle(brandColor)
                }
            }
        }
        .tint(brandColor)
        .preferredColorScheme(.dark)
    }
}

private struct HosieryColorInventorySheet: View {
    @State private var itemToEdit: HosieryItem?

    let colorGroup: HosieryColorGroup
    let backgroundColor: Color
    let brandColor: Color
    let cardColor: Color

    var body: some View {
        NavigationStack {
            ZStack {
                backgroundColor
                    .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(colorGroup.items) { item in
                            Button {
                                itemToEdit = item
                            } label: {
                                HosierySizeInventoryRow(item: item, brandColor: brandColor, cardColor: cardColor)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle(colorGroup.color)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(backgroundColor, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .sheet(item: $itemToEdit) { item in
                HosieryItemFormView(item: item, backgroundColor: backgroundColor, brandColor: brandColor, cardColor: cardColor)
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct HosierySizeInventoryRow: View {
    let item: HosieryItem
    let brandColor: Color
    let cardColor: Color

    private var displaySize: String {
        let trimmedSize = item.size.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedSize.isEmpty ? "未标注尺码" : trimmedSize
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(displaySize)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)

                Text(item.isWorn ? "已穿" : "未穿")
                    .font(.caption)
                    .foregroundStyle(item.isWorn ? brandColor : .white.opacity(0.56))
            }

            Spacer()

            Text("x\(item.quantity)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(brandColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(brandColor.opacity(0.18), in: Capsule())

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white.opacity(0.36))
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
