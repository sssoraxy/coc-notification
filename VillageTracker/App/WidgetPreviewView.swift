import SwiftUI
import WidgetKit

struct WidgetPreviewView: View {
    @EnvironmentObject private var model: AppModel
    @State private var theme: AppTheme = .elixir
    @State private var style: ProgressStyle = .bars
    @State private var accountTag: String?

    private var database: Database { model.database.accounts.isEmpty ? PreviewData.database() : model.database }
    private var selectedAccountName: String {
        guard !model.database.accounts.isEmpty else { return "示例村庄" }
        guard let accountTag else { return "全部村庄" }
        return model.database.accounts[accountTag]?.name ?? "全部村庄"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                accountSummary
                previewControls
                previewSection(title: "小号", dimensions: "2 × 2") {
                    HStack {
                        Spacer(minLength: 0)
                        panel(.systemSmall, width: 170, height: 170)
                        Spacer(minLength: 0)
                    }
                }
                previewSection(title: "中号", dimensions: "4 × 2") {
                    panel(.systemMedium, width: 344, height: 170)
                }
                previewSection(title: "大号", dimensions: "4 × 4") {
                    panel(.systemLarge, width: 344, height: 360)
                }
                Button {
                    Task {
                        await model.mutate {
                            $0.settings.theme = theme
                            $0.settings.progress = style
                        }
                        model.showToast("已设为桌面卡片默认外观。")
                    }
                } label: {
                    Label("设为默认外观", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.borderedProminent)
                .tint(AppPalette.accent)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(AppPalette.background.ignoresSafeArea())
        .navigationTitle("桌面卡片预览")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            theme = model.theme
            style = model.database.settings.progress
            accountTag = database.accounts.isEmpty ? nil : WidgetAccountSelection.tag(for: nil, in: database)
        }
    }

    private var accountSummary: some View {
        HStack(spacing: 14) {
            Image(systemName: theme.symbol)
                .font(.system(size: 20, weight: .semibold))
                .frame(width: 46, height: 46)
                .background(.white.opacity(theme == .mono ? 0.55 : 0.13), in: RoundedRectangle(cornerRadius: 15))
            VStack(alignment: .leading, spacing: 4) {
                Text(selectedAccountName)
                    .font(.headline)
                    .lineLimit(1)
                Text(model.database.accounts.isEmpty ? "使用虚构数据预览布局" : "桌面卡片外观预览")
                    .font(.caption)
                    .foregroundStyle(theme.secondaryForeground)
            }
            Spacer(minLength: 0)
            Image(systemName: "rectangle.on.rectangle.angled")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(theme.secondaryForeground)
        }
        .foregroundStyle(theme.foreground)
        .padding(16)
        .background { ThemeBackground(theme: theme) }
        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 23, style: .continuous)
                .strokeBorder(theme.accent.opacity(theme == .mono ? 0.13 : 0.28), lineWidth: 1)
        }
    }

    private var previewControls: some View {
        VStack(spacing: 0) {
            Picker(selection: $accountTag) {
                Text("全部村庄").tag(String?.none)
                ForEach(database.orderedAccounts) { account in
                    Text(account.name).tag(Optional(account.tag))
                }
            } label: {
                controlLabel("村庄", value: selectedAccountName, symbol: "house.fill")
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("previewAccountPicker")

            controlDivider

            Picker(selection: $theme) {
                ForEach(AppTheme.allCases) { Text($0.title).tag($0) }
            } label: {
                controlLabel("主题", value: theme.title, symbol: "paintpalette.fill")
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("previewThemePicker")

            controlDivider

            Picker(selection: $style) {
                ForEach(ProgressStyle.allCases) { Text($0.title).tag($0) }
            } label: {
                controlLabel("进度样式", value: style.title, symbol: "chart.bar.fill")
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("previewStylePicker")
        }
        .padding(.horizontal, 14)
        .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.045), lineWidth: 1)
        }
    }

    private var controlDivider: some View {
        Divider().padding(.leading, 37)
    }

    private func controlLabel(_ title: String, value: String, symbol: String) -> some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(AppPalette.accent)
                .frame(width: 26)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Image(systemName: "chevron.up.chevron.down")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 15)
        .contentShape(Rectangle())
    }

    private func previewSection<Content: View>(
        title: String,
        dimensions: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Text(dimensions)
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(.secondary)
            }
            content()
        }
    }

    private func panel(_ family: WidgetFamily, width: CGFloat, height: CGFloat) -> some View {
        WidgetPanel(database: database, accountTag: accountTag, date: Date(), family: family, theme: theme, style: style, preview: true)
            .frame(maxWidth: width)
            .frame(height: height)
            .background { ThemeBackground(theme: theme) }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(theme.accent.opacity(theme == .mono ? 0.14 : 0.25), lineWidth: 1)
            }
            .shadow(color: theme.accent.opacity(theme == .mono ? 0.07 : 0.14), radius: 16, x: 0, y: 8)
    }
}
