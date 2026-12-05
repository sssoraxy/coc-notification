import SwiftUI

struct GameUpdatesView: View {
    var body: some View {
        Form {
            Section("已有建筑新增等级") {
                Text("重新导入游戏数据即可。应用直接读取导出的当前等级和剩余时间，没有写死最高等级；完成提醒不依赖在线资料。")
                Text("设置中的「刷新游戏资料、战争与图标」会立即尝试下载新资料。平时升级时长资料每 7 天检查一次；图片与完整时长是否已有新等级，取决于资料源是否更新。")
            }
            Section("全新建筑或新机制") {
                Text("新编号仍可按导出的计时追踪，但内置名称表没有收录时会显示分类与编号，完整时长未知时显示估算进度。新增名称、特殊加速或数据格式变化，需要安装更新后的 App。")
            }
            Section("安装新版 App") {
                Text("获取新版 IPA 后，沿用原签名身份、主应用包名和 App Group 重签，再覆盖安装。先保留当前应用，不要先卸载；安装后打开应用并同步一次最新村庄数据，更新完成提醒。")
                Text("当前采用 IPA 手动更新，没有自动下载或安装新版 App 的服务。")
            }
        }.navigationTitle("游戏与 App 更新").navigationBarTitleDisplayMode(.inline)
    }
}
