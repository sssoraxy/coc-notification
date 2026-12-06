import SwiftUI
import WidgetKit

struct ThemeSelectionView: View {
    @EnvironmentObject private var model: AppModel
    private let date: Date
    private let database: Database

    init() {
        let now = Date()
        date = now
        database = PreviewData.database(now: now)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                Text("每个主题都有独立的材质、边框、字体和进度设计。点击选择，应用卡片和跟随应用的小组件会一起更新。")
                    .font(.subheadline).foregroundStyle(.secondary)
                ForEach(AppTheme.allCases) { theme in
                    Button {
                        Task { await model.mutate { $0.settings.theme = theme } }
                    } label: {
                        VStack(alignment: .leading, spacing: 9) {
                            HStack {
                                Text(theme.title).font(.headline)
                                Spacer()
                                if model.theme == theme {
                                    Label("已选择", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(AppPalette.accent)
                                }
                            }
                            Text(theme.detail).font(.caption).foregroundStyle(.secondary)
                            WidgetPanel(database: database, accountTag: database.settings.widgetAccountTag, date: date,
                                        family: .systemMedium, theme: theme, style: .bars, preview: true)
                                .frame(height: 170)
                                .background { ThemeBackground(theme: theme) }
                                .clipShape(RoundedRectangle(cornerRadius: 22))
                                .allowsHitTesting(false)
                        }.foregroundStyle(.primary).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("themeChoice-\(theme.rawValue)")
                        .accessibilityValue(model.theme == theme ? "已选择" : "未选择")
                }
            }.padding(18)
        }.navigationTitle("主题与卡片风格").navigationBarTitleDisplayMode(.inline)
    }
}
