import SwiftUI
import WidgetKit

struct WidgetPreviewView: View {
    @EnvironmentObject private var model: AppModel
    @State private var theme: AppTheme = .elixir
    @State private var style: ProgressStyle = .bars
    @State private var accountTag: String?
    private var database: Database { model.database.accounts.isEmpty ? PreviewData.database() : model.database }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Picker("主题", selection: $theme) { ForEach(AppTheme.allCases) { Text($0.title).tag($0) } }.pickerStyle(.menu)
                Text(theme.detail).font(.subheadline).foregroundStyle(.secondary)
                Picker("样式", selection: $style) { ForEach(ProgressStyle.allCases) { Text($0.title).tag($0) } }.pickerStyle(.menu)
                Picker("账号", selection: $accountTag) {
                    Text("全部村庄").tag(String?.none)
                    ForEach(database.orderedAccounts) { account in Text(account.name).tag(Optional(account.tag)) }
                }.pickerStyle(.menu)
                Text(model.database.accounts.isEmpty ? "示例数据 · 不会安排任何通知" : "使用当前账号的真实数据").font(.caption).foregroundStyle(.secondary)
                panel(.systemSmall, width: 170, height: 170)
                panel(.systemMedium, width: 344, height: 170)
                panel(.systemLarge, width: 344, height: 360)
                Button("设为默认外观") { Task { await model.mutate { $0.settings.theme = theme; $0.settings.progress = style } } }.buttonStyle(.borderedProminent)
                Text("预览仅展示布局，桌面实际尺寸随设备变化。「当前账号」卡片跟随应用；「自选账号」卡片可长按编辑。") .font(.caption).foregroundStyle(.secondary)
            }.padding(20)
        }.navigationTitle("桌面卡片预览").navigationBarTitleDisplayMode(.inline)
            .onAppear {
                theme = model.theme; style = model.database.settings.progress
                accountTag = database.accounts.isEmpty ? nil : WidgetAccountSelection.tag(for: nil, in: database)
            }
    }
    private func panel(_ family: WidgetFamily, width: CGFloat, height: CGFloat) -> some View {
        WidgetPanel(database: database, accountTag: accountTag, date: Date(), family: family, theme: theme, style: style, preview: true)
            .frame(maxWidth: width).frame(height: height).background { ThemeBackground(theme: theme) }
            .clipShape(RoundedRectangle(cornerRadius: 24))
    }
}
