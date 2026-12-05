import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ImportView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var chooseFile = false
    @State private var manual = false
    @State private var text = ""
    @FocusState private var editing: Bool

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                if manual {
                    Text("手动粘贴完整数据导出").font(.subheadline).foregroundStyle(.secondary)
                    TextEditor(text: $text).font(.system(.caption, design: .monospaced)).focused($editing)
                        .frame(height: 180).scrollContentBackground(.hidden).padding(10)
                        .background(AppPalette.background, in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityIdentifier("villageJSONEditor")
                    Button {
                        editing = false
                        Task { await model.importText(text) }
                    } label: { Text("导入并安排通知").frame(maxWidth: .infinity).padding(.vertical, 7) }
                        .buttonStyle(.borderedProminent).disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.isImporting)
                        .accessibilityIdentifier("confirmVillageImport")
                    Button("返回快捷导入") { editing = false; manual = false }
                    Spacer(minLength: 0)
                } else {
                    Text("在游戏中复制最新数据导出，点击下方按钮即可添加村庄。")
                        .font(.system(size: 14)).foregroundStyle(.secondary)
                    Button { Task { await model.importClipboard() } } label: {
                        HStack {
                            if model.isImporting { ProgressView() }
                            else { Image(systemName: "doc.on.clipboard") }
                            Text("读取剪贴板并导入")
                        }.frame(maxWidth: .infinity).padding(.vertical, 8)
                    }.buttonStyle(.borderedProminent).disabled(model.isImporting).accessibilityIdentifier("pasteVillageClipboard")
                    HStack(spacing: 12) {
                        ClipboardPasteControl(isEnabled: !model.isImporting) { result in
                            switch result {
                            case .success(let value): Task { await model.importText(value) }
                            case .failure(let error): model.showToast(error.localizedDescription)
                            }
                        }
                        Button { chooseFile = true } label: {
                            Label("从文件导入", systemImage: "doc").font(.system(size: 16))
                                .padding(.horizontal, 12).frame(height: 33)
                                .foregroundStyle(AppPalette.accent)
                                .background(Color(uiColor: ImportButtonPalette.background), in: Capsule())
                        }.buttonStyle(.plain).disabled(model.isImporting).opacity(model.isImporting ? 0.5 : 1)
                    }
                    Button("手动粘贴文本") { manual = true }.font(.caption)
                    Text("导入后会自动更新桌面卡片和系统提醒。") .font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }.padding(20).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(AppPalette.surface)
                .navigationTitle(manual ? "手动导入" : "添加村庄").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                    ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("完成") { editing = false } }
                }
                .fileImporter(isPresented: $chooseFile, allowedContentTypes: [.json, .plainText]) { result in
                    do {
                        let url = try result.get()
                        let access = url.startAccessingSecurityScopedResource()
                        defer { if access { url.stopAccessingSecurityScopedResource() } }
                        let contents = try String(contentsOf: url, encoding: .utf8)
                        Task { await model.importText(contents) }
                    } catch { model.showToast(error.localizedDescription) }
                }
        }.presentationDetents(manual ? [.large] : [.height(330)]).presentationDragIndicator(.visible)
            .overlay(alignment: .top) { ToastBanner() }
    }
}

private enum ImportButtonPalette {
    static var background: UIColor {
        UIColor { traits in
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            var baseRed: CGFloat = 0, baseGreen: CGFloat = 0, baseBlue: CGFloat = 0
            UIColor(AppPalette.accent).resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            UIColor(AppPalette.surface).resolvedColor(with: traits).getRed(&baseRed, green: &baseGreen, blue: &baseBlue, alpha: &alpha)
            // UIPasteControl uses an opaque base color; blend the tint before
            // passing it in so both controls retain the same pale background.
            return UIColor(red: red * 0.14 + baseRed * 0.86,
                           green: green * 0.14 + baseGreen * 0.86,
                           blue: blue * 0.14 + baseBlue * 0.86, alpha: 1)
        }
    }
}

private struct ClipboardPasteControl: UIViewRepresentable {
    var isEnabled: Bool
    var onPaste: (Result<String, Error>) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPaste: onPaste) }
    func makeUIView(context: Context) -> UIPasteControl {
        let configuration = UIPasteControl.Configuration()
        configuration.displayMode = .iconAndLabel
        configuration.cornerStyle = .capsule
        configuration.baseForegroundColor = UIColor(AppPalette.accent)
        configuration.baseBackgroundColor = ImportButtonPalette.background
        let control = UIPasteControl(configuration: configuration)
        control.target = context.coordinator
        control.accessibilityLabel = "系统粘贴并导入"
        control.accessibilityIdentifier = "systemPasteVillageClipboard"
        return control
    }
    func updateUIView(_ control: UIPasteControl, context: Context) {
        control.isEnabled = isEnabled
        context.coordinator.onPaste = onPaste
    }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIPasteControl, context: Context) -> CGSize? {
        uiView.intrinsicContentSize
    }

    @MainActor
    final class Coordinator: UIResponder {
        var onPaste: (Result<String, Error>) -> Void
        init(onPaste: @escaping (Result<String, Error>) -> Void) {
            self.onPaste = onPaste
            super.init()
            pasteConfiguration = UIPasteConfiguration(forAccepting: NSString.self)
        }
        override func paste(itemProviders: [NSItemProvider]) {
            Task {
                do {
                    var values: [String] = []
                    for provider in itemProviders where provider.canLoadObject(ofClass: NSString.self) {
                        let text: String = try await withCheckedThrowingContinuation { continuation in
                            _ = provider.loadObject(ofClass: NSString.self) { object, error in
                                if let text = object as? String { continuation.resume(returning: text) }
                                else { continuation.resume(throwing: error ?? TrackerError.message("无法读取剪贴板中的文本。")) }
                            }
                        }
                        values.append(text)
                    }
                    onPaste(.success(values.joined(separator: "\n")))
                } catch { onPaste(.failure(error)) }
            }
        }
    }
}

struct ToastBanner: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        if let toast = model.toast {
            HStack(spacing: 8) {
                Image(systemName: "info.circle.fill").foregroundStyle(AppPalette.accent)
                Text(toast).font(.system(size: 13, weight: .medium)).lineLimit(3)
            }.padding(.horizontal, 14).padding(.vertical, 11).frame(maxWidth: 340)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
                .padding(.horizontal, 20).padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture { model.toast = nil }
                .accessibilityIdentifier("statusToast")
        }
    }
}
