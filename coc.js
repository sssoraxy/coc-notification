// Variables used by Scriptable.
// These must be at the very top of the file. Do not edit.
// icon-color: deep-blue; icon-glyph: hammer;

/*
 * 部落冲突 升级追踪器 — Scriptable 脚本
 *
 * 非官方粉丝作品。本作品为玩家自制，未获 Supercell 认可。
 * 详情见 Supercell 粉丝内容政策：www.supercell.com/fan-content-policy
 *
 * 致谢：物品图片、游戏数据与免费 API 代理来自 ClashKing（clashk.ing）。
 * 可选的自带密钥通道走 RoyaleAPI 代理（cocproxy.royaleapi.dev）。
 *
 * 功能
 *   • 从剪贴板读取《部落冲突》的“数据导出”
 *     （设置 → 更多设置 → 数据导出 → 复制）
 *   • 按玩家标签记住每个账号（数量不限）
 *   • 为每一处建筑工人 / 实验室 / 战宠 / 建筑大师基地升级，
 *     在恰好完成的那一刻安排一条 iPhone 通知
 *   • 绘制主屏小组件（小 / 中 / 大），展示所有账号
 *
 * 运行方式
 *   • 由“快捷指令”自动化触发（“当部落冲突关闭时”）
 *       → 若剪贴板中有新的导出数据，则静默导入
 *   • 在 Scriptable 中点按本脚本
 *       → 导入剪贴板（若有新的），然后弹出菜单
 *         （查看升级、重命名账号、建筑工人数量、测试提醒…）
 *   • 作为小组件 → 显示总览面板
 *       小组件参数（可选）：账号名称，例如  Main
 *       → 该小组件只显示这一个账号，并列出全部升级
 */

// ───────────────────────── 可修改的设置 ─────────────────────────

// 每次导入数据导出后，发一条简短的“✅ 已更新”通知。
const CONFIRM_IMPORT = true;

// 点按通知或升级条目时打开什么。
// "clashofclans://" 会直接打开游戏。
const CLASH_URL = "clashofclans://";

// 每个小组件顶部显示的标题。
const HEADING = "部落升级";

// 重命名账号时提供的快捷名称。
const NAME_SUGGESTIONS = []; // 例如 ["Main", "Mini 1", "Mini 2"] — 重命名时的快捷选项

// 可选：从 ClashKing 的公开游戏数据中获取更完整的物品名称。
// 如果连不上，则使用下面的内置名称。
const REMOTE_NAME_URLS = [
  "https://assets.clashk.ing/static_data.json",
  "https://assets.clashk.ing/static_data",
];

// ─────────────────────────── 内置物品名称 ───────────────────────────
// 导出数据中的 "data" id → 英文名。
// 注意：这张表同时用于生成 ClashKing 的图片地址（slug），
// 因此必须保留英文原名，不能改成中文。
const NAMES = {
  // 建筑（家乡 / 建筑大师基地）
  1000000: "Army Camp", 1000001: "Town Hall", 1000002: "Elixir Collector",
  1000003: "Elixir Storage", 1000004: "Gold Mine", 1000005: "Gold Storage",
  1000006: "Barracks", 1000007: "Laboratory", 1000008: "Cannon",
  1000009: "Archer Tower", 1000010: "Wall", 1000011: "Wizard Tower",
  1000012: "Air Defense", 1000013: "Mortar", 1000014: "Clan Castle",
  1000015: "Builder's Hut", 1000019: "Hidden Tesla", 1000020: "Spell Factory",
  1000021: "X-Bow", 1000023: "Dark Elixir Drill", 1000024: "Dark Elixir Storage",
  1000026: "Dark Barracks", 1000027: "Inferno Tower", 1000028: "Air Sweeper",
  1000029: "Dark Spell Factory", 1000031: "Eagle Artillery", 1000032: "Bomb Tower",
  1000033: "Wall", 1000034: "Builder Hall", 1000035: "Elixir Collector",
  1000036: "Elixir Storage", 1000037: "Gold Mine", 1000038: "Gold Storage",
  1000039: "Clock Tower", 1000040: "Builder Barracks", 1000041: "Double Cannon",
  1000042: "Army Camp", 1000043: "Hidden Tesla", 1000044: "Cannon",
  1000045: "Multi Mortar", 1000046: "Star Laboratory", 1000047: "B.O.T.O's Shack",
  1000048: "Archer Tower", 1000049: "Reinforcement Camp", 1000050: "Firecrackers",
  1000051: "Guard Post", 1000052: "Mega Tesla", 1000053: "Battle Machine",
  1000054: "Air Bombs", 1000055: "Crusher", 1000056: "Roaster",
  1000057: "Giant Cannon", 1000058: "Gem Mine", 1000059: "Workshop",
  1000063: "Lava Launcher", 1000064: "B.O.B's Hut", 1000065: "B.O.B Control",
  1000067: "Scattershot", 1000068: "Pet House", 1000070: "Blacksmith",
  1000071: "Hero Hall", 1000072: "Spell Tower", 1000077: "Monolith",
  1000078: "O.T.T.O's Outpost", 1000079: "Multi-Gear Tower", 1000080: "Battle Copter",
  1000081: "X-Bow", 1000082: "Healing Hut", 1000084: "Multi-Archer Tower",
  1000085: "Ricochet Cannon", 1000086: "Revenge Tower", 1000089: "Firespitter",
  1000093: "Helper Hut", 1000097: "Crafting Station", 1000102: "Super Wizard Tower",
  1000105: "Guardian Shrine", 1000106: "Squad Barracks", 1000107: "Spiky Tower",
  1000108: "Firecracker Tower",

  // 兵种与攻城器械
  4000000: "Barbarian", 4000001: "Archer", 4000002: "Goblin",
  4000003: "Giant", 4000004: "Wall Breaker", 4000005: "Balloon",
  4000006: "Wizard", 4000007: "Healer", 4000008: "Dragon",
  4000009: "P.E.K.K.A", 4000010: "Minion", 4000011: "Hog Rider",
  4000012: "Valkyrie", 4000013: "Golem", 4000015: "Witch",
  4000017: "Lava Hound", 4000022: "Bowler", 4000023: "Baby Dragon",
  4000024: "Miner", 4000026: "Super Barbarian", 4000027: "Super Archer",
  4000028: "Super Wall Breaker", 4000029: "Super Giant", 4000030: "Ice Wizard",
  4000031: "Raged Barbarian", 4000032: "Sneaky Archer", 4000033: "Beta Minion",
  4000034: "Boxer Giant", 4000035: "Bomber", 4000036: "Power P.E.K.K.A",
  4000037: "Cannon Cart", 4000038: "Drop Ship", 4000041: "Baby Dragon",
  4000042: "Night Witch", 4000045: "Battle Ram", 4000047: "Royal Ghost",
  4000048: "Pumpkin Barbarian", 4000050: "Giant Skeleton", 4000051: "Wall Wrecker",
  4000052: "Battle Blimp", 4000053: "Yeti", 4000055: "Sneaky Goblin",
  4000056: "Super Miner", 4000057: "Rocket Balloon", 4000058: "Ice Golem",
  4000059: "Electro Dragon", 4000061: "Skeleton Barrel", 4000062: "Stone Slammer",
  4000063: "Inferno Dragon", 4000064: "Super Valkyrie", 4000065: "Dragon Rider",
  4000066: "Super Witch", 4000067: "M.E.C.H.A", 4000070: "Hog Glider",
  4000072: "Party Wizard", 4000075: "Siege Barracks", 4000076: "Ice Hound",
  4000080: "Super Bowler", 4000081: "Super Dragon", 4000082: "Headhunter",
  4000083: "Super Wizard", 4000084: "Super Minion", 4000087: "Log Launcher",
  4000091: "Flame Flinger", 4000092: "Battle Drill", 4000094: "Ram Rider",
  4000095: "Electro Titan", 4000097: "Apprentice Warden", 4000098: "Super Hog Rider",
  4000101: "Barcher", 4000102: "Witch Golem", 4000103: "Hog Wizard",
  4000104: "Lavaloon", 4000106: "Electrofire Wizard", 4000109: "Ruin Witch",
  4000110: "Root Rider", 4000118: "C.O.O.K.I.E", 4000119: "Firecracker",
  4000120: "Azure Dragon", 4000121: "Barbarian Kicker", 4000122: "Giant Thrower",
  4000123: "Druid", 4000125: "Broom Witch", 4000130: "Ice Minion",
  4000132: "Thrower", 4000135: "Troop Launcher", 4000136: "Debt Collector",
  4000142: "Snake Barrel", 4000147: "Super Yeti", 4000150: "Furnace",
  4000156: "Giant Giant", 4000157: "K.A.N.E", 4000158: "The Disarmer",
  4000159: "YEETer", 4000167: "Meteor Golem", 4000177: "Meteor Golem",
  4000185: "Elephant Rider", 4000188: "Sky Wagon", 4000190: "Yeti Undertaker",
  4000194: "Totem Thrower", 4000195: "Barch Squad", 4000196: "Giant Wizard Squad",
  4000197: "Wall Breaker Squad", 4000198: "Minion Squad", 4000199: "Balloon Squad",
  4000200: "Golem Witch Squad", 4000201: "Hog Rider Squad", 4000202: "Miner Squad",
  4000203: "Healer Squad", 4000204: "P.E.K.K.A Titan Squad", 4000205: "Dragons Squad",
  4000206: "Baby Dragon Squad",

  // 陷阱
  12000000: "Bomb", 12000001: "Spring Trap", 12000002: "Giant Bomb",
  12000005: "Air Bomb", 12000006: "Seeking Air Mine", 12000008: "Skeleton Trap",
  12000010: "Spring Trap", 12000011: "Push Trap", 12000013: "Mine",
  12000014: "Mega Mine", 12000016: "Tornado Trap", 12000020: "Giga Bomb",

  // 法术
  26000000: "Lightning Spell", 26000001: "Healing Spell", 26000002: "Rage Spell",
  26000003: "Jump Spell", 26000005: "Freeze Spell", 26000006: "Santa's Surprise",
  26000009: "Poison Spell", 26000010: "Earthquake Spell", 26000011: "Haste Spell",
  26000016: "Clone Spell", 26000017: "Skeleton Spell", 26000028: "Bat Spell",
  26000035: "Invisibility Spell", 26000053: "Recall Spell", 26000070: "Overgrowth Spell",
  26000073: "Bag of Frostmites", 26000098: "Revive Spell", 26000109: "Ice Block Spell",
  26000120: "Totem Spell", 26000123: "Angry Spell", 26000153: "Heroic Spell",

  // 英雄
  28000000: "Barbarian King", 28000001: "Archer Queen", 28000002: "Grand Warden",
  28000003: "Battle Machine", 28000004: "Royal Champion", 28000005: "Battle Copter",
  28000006: "Minion Prince", 28000007: "Dragon Duke",

  // 战宠
  73000000: "L.A.S.S.I", 73000001: "Mighty Yak", 73000002: "Electro Owl",
  73000003: "Unicorn", 73000004: "Phoenix", 73000007: "Poison Lizard",
  73000008: "Diggy", 73000009: "Frosty", 73000010: "Spirit Fox",
  73000011: "Angry Jelly", 73000016: "Sneezy", 73000017: "Greedy Raven",

  // 英雄装备
  90000000: "Barbarian Puppet", 90000001: "Rage Vial", 90000002: "Archer Puppet",
  90000003: "Invisibility Vial", 90000004: "Eternal Tome", 90000005: "Life Gem",
  90000006: "Seeking Shield", 90000007: "Royal Gem", 90000008: "Earthquake Boots",
  90000009: "Hog Rider Puppet", 90000010: "Giant Gauntlet", 90000011: "Vampstache",
  90000012: "Haste Vial", 90000013: "Rocket Spear", 90000014: "Spiky Ball",
  90000015: "Frozen Arrow", 90000016: "Monolith Arrow", 90000017: "Giant Arrow",
  90000019: "Heroic Torch", 90000020: "Healer Puppet", 90000022: "Fireball",
  90000024: "Rage Gem", 90000032: "Snake Bracelet", 90000034: "Healing Tome",
  90000035: "Dark Crown", 90000039: "Magic Mirror", 90000040: "Electro Boots",
  90000041: "Lavaloon Puppet", 90000042: "Henchmen Puppet", 90000043: "Dark Orb",
  90000044: "Metal Pants", 90000047: "Noble Iron", 90000048: "Action Figure",
  90000049: "Meteor Staff", 90000050: "Frost Flake", 90000051: "Stick Horse",
  90000052: "Fire Heart", 90000053: "Rocket Backpack", 90000056: "Stun Blaster",
  90000057: "Flame Blower", 90000059: "Electro Fangs", 90000060: "Revenge Deck",
  90000061: "Portal Pendant",

  // 守卫
  107000000: "Longshot", 107000001: "Smasher", 107000008: "Logger",
};

// 显示用的中文名称（同一套 id）。任何缺失的条目会回退到上面的英文名。
const NAMES_ZH = {
  // 建筑（家乡 / 建筑大师基地）
  1000000: "兵营", 1000001: "大本营", 1000002: "圣水收集器",
  1000003: "圣水瓶", 1000004: "金矿", 1000005: "储金罐",
  1000006: "训练营", 1000007: "实验室", 1000008: "加农炮",
  1000009: "箭塔", 1000010: "城墙", 1000011: "法师塔",
  1000012: "防空火箭", 1000013: "迫击炮", 1000014: "部落城堡",
  1000015: "建筑工人小屋", 1000019: "特斯拉电磁塔", 1000020: "法术工厂",
  1000021: "十字连弩", 1000023: "暗黑重油钻井", 1000024: "暗黑重油罐",
  1000026: "暗黑训练营", 1000027: "地狱之塔", 1000028: "空气炮",
  1000029: "暗黑法术工厂", 1000031: "天鹰火炮", 1000032: "炸弹塔",
  1000033: "城墙", 1000034: "建筑大师大本营", 1000035: "圣水收集器",
  1000036: "圣水瓶", 1000037: "金矿", 1000038: "储金罐",
  1000039: "时光钟楼", 1000040: "建筑大师训练营", 1000041: "双管加农炮",
  1000042: "兵营", 1000043: "特斯拉电磁塔", 1000044: "加农炮",
  1000045: "多管迫击炮", 1000046: "星空实验室", 1000047: "博仔棚屋",
  1000048: "箭塔", 1000049: "预备营", 1000050: "防空火炮",
  1000051: "守卫岗哨", 1000052: "超级特斯拉电磁塔", 1000053: "战争机器",
  1000054: "空中炸弹发射器", 1000055: "撼地巨石", 1000056: "熔岩火炮",
  1000057: "巨型加农炮", 1000058: "宝石矿井", 1000059: "攻城机器工坊",
  1000063: "熔岩发射器", 1000064: "小博木屋", 1000065: "小博控制室",
  1000067: "投石炮", 1000068: "战宠小屋", 1000070: "铁匠铺",
  1000071: "英雄殿堂", 1000072: "法术塔", 1000077: "擎天巨柱",
  1000078: "奥仔哨站", 1000079: "复合机械塔", 1000080: "战斗直升机",
  1000081: "十字连弩", 1000082: "治疗小屋", 1000084: "多人箭塔",
  1000085: "跳弹加农炮", 1000086: "反击之塔", 1000089: "火焰喷射器",
  1000093: "帮手小屋", 1000097: "精制台", 1000102: "超级法师塔",
  1000105: "守卫神殿", 1000106: "小队训练营", 1000107: "尖刺塔",
  1000108: "烟花炮手塔",

  // 兵种与攻城器械
  4000000: "野蛮人", 4000001: "弓箭手", 4000002: "哥布林",
  4000003: "巨人", 4000004: "炸弹人", 4000005: "气球兵",
  4000006: "法师", 4000007: "天使", 4000008: "飞龙",
  4000009: "皮卡超人", 4000010: "亡灵", 4000011: "野猪骑士",
  4000012: "瓦基丽武神", 4000013: "戈仑石人", 4000015: "女巫",
  4000017: "熔岩猎犬", 4000022: "巨石投手", 4000023: "飞龙宝宝",
  4000024: "掘地矿工", 4000026: "超级野蛮人", 4000027: "超级弓箭手",
  4000028: "超级炸弹人", 4000029: "超级巨人", 4000030: "寒冰法师",
  4000031: "狂暴野蛮人", 4000032: "隐秘弓箭手", 4000033: "异变亡灵",
  4000034: "巨人拳击手", 4000035: "炸弹兵", 4000036: "雷霆皮卡",
  4000037: "加农炮战车", 4000038: "骷髅气球", 4000041: "飞龙宝宝",
  4000042: "暗夜女巫", 4000045: "野蛮人攻城槌", 4000047: "皇家幽灵",
  4000048: "南瓜野蛮人", 4000050: "骷髅巨人", 4000051: "攻城战车",
  4000052: "攻城飞艇", 4000053: "大雪怪", 4000055: "隐秘哥布林",
  4000056: "超级矿工", 4000057: "火箭气球兵", 4000058: "戈仑冰人",
  4000059: "雷电飞龙", 4000061: "骷髅飞桶", 4000062: "攻城气球",
  4000063: "地狱飞龙", 4000064: "超级瓦基丽武神", 4000065: "龙骑士",
  4000066: "超级女巫", 4000067: "机甲超人", 4000070: "野猪飞骑",
  4000072: "派对法师", 4000075: "攻城训练营", 4000076: "寒冰猎犬",
  4000080: "超级巨石投手", 4000081: "超级飞龙", 4000082: "英雄猎手",
  4000083: "超级法师", 4000084: "超级亡灵", 4000087: "攻城滚木车",
  4000091: "攻城烈焰车", 4000092: "攻城钻机", 4000094: "蛮羊骑士",
  4000095: "雷霆泰坦", 4000097: "守护者学徒", 4000098: "超级野猪骑士",
  4000101: "野蛮箭手", 4000102: "女巫戈仑", 4000103: "野猪法师",
  4000104: "熔岩气球", 4000106: "电火法师", 4000109: "废墟女巫",
  4000110: "根蔓骑士", 4000118: "饼干皮卡", 4000119: "烟花炮手",
  4000120: "驭水青龙", 4000121: "任意球野蛮人", 4000122: "边线球巨人",
  4000123: "德鲁伊", 4000125: "扫帚女巫", 4000130: "寒冰亡灵",
  4000132: "巨矛投手", 4000135: "部队发射器", 4000136: "收债哥布林",
  4000142: "灵蛇飞桶", 4000147: "超级大雪怪", 4000150: "烈焰熔炉",
  4000156: "霸天巨人", 4000157: "皮卡凯恩", 4000158: "铁臂终结者",
  4000159: "战吼狂人", 4000167: "陨石戈仑", 4000177: "陨石戈仑",
  4000185: "大象骑士", 4000188: "空中战车", 4000190: "送葬者大雪怪",
  4000194: "图腾投手", 4000195: "野蛮人弓箭手小队", 4000196: "巨人法师小队",
  4000197: "炸弹人小队", 4000198: "亡灵小队", 4000199: "气球兵小队",
  4000200: "女巫戈仑小队", 4000201: "野猪骑士小队", 4000202: "掘地矿工小队",
  4000203: "天使小队", 4000204: "皮卡泰坦小队", 4000205: "飞龙小队",
  4000206: "飞龙宝宝小队",

  // 陷阱
  12000000: "隐形炸弹", 12000001: "隐形弹簧", 12000002: "巨型炸弹",
  12000005: "空中炸弹", 12000006: "搜空地雷", 12000008: "骷髅陷阱",
  12000010: "隐形弹簧", 12000011: "弹射陷阱", 12000013: "地雷",
  12000014: "巨型地雷", 12000016: "飓风陷阱", 12000020: "终极炸弹",

  // 法术
  26000000: "雷电法术", 26000001: "疗伤法术", 26000002: "狂暴法术",
  26000003: "弹跳法术", 26000005: "冰冻法术", 26000006: "圣诞奇袭",
  26000009: "毒药法术", 26000010: "地震法术", 26000011: "急速法术",
  26000016: "镜像法术", 26000017: "骷髅法术", 26000028: "蝙蝠法术",
  26000035: "隐形法术", 26000053: "回溯法术", 26000070: "疯狂蔓生法术",
  26000073: "袋装小冰怪", 26000098: "复苏法术", 26000109: "冰障法术",
  26000120: "图腾法术", 26000123: "愤怒法术", 26000153: "英勇法术",

  // 英雄
  28000000: "野蛮人之王", 28000001: "弓箭女皇", 28000002: "大守护者",
  28000003: "战争机器", 28000004: "飞盾战神", 28000005: "战斗直升机",
  28000006: "亡灵王子", 28000007: "飞龙公爵",

  // 战宠
  73000000: "莱希", 73000001: "大牦", 73000002: "闪枭",
  73000003: "独角", 73000004: "凤凰", 73000007: "猛蜥",
  73000008: "地兽", 73000009: "冰牙", 73000010: "灵狐",
  73000011: "愤怒水母", 73000016: "阿啾", 73000017: "贪婪渡鸦",

  // 英雄装备
  90000000: "野蛮人木偶", 90000001: "狂暴药水瓶", 90000002: "弓箭手木偶",
  90000003: "隐形药水瓶", 90000004: "永恒书卷", 90000005: "生命宝石",
  90000006: "寻踪飞盾", 90000007: "皇家宝石", 90000008: "地震金靴",
  90000009: "野猪骑士木偶", 90000010: "巨型手套", 90000011: "治疗胡须",
  90000012: "急速药水瓶", 90000013: "火箭飞矛", 90000014: "尖刺足球",
  90000015: "冰封箭矢", 90000016: "擎天箭矢", 90000017: "巨型箭矢",
  90000019: "英雄火炬", 90000020: "天使木偶", 90000022: "巨大火球",
  90000024: "狂暴宝石", 90000032: "灵蛇手镯", 90000034: "治疗书卷",
  90000035: "暗黑皇冠", 90000039: "克隆魔镜", 90000040: "雷电战靴",
  90000041: "熔岩气球玩偶", 90000042: "护卫玩偶", 90000043: "暗黑魔球",
  90000044: "铁甲短裤", 90000047: "贵族哑铃", 90000048: "动作人偶",
  90000049: "陨石法杖", 90000050: "冷冽冰晶", 90000051: "木棍马驹",
  90000052: "烈焰之心", 90000053: "火箭背包", 90000056: "爆震器",
  90000057: "助燃器", 90000059: "雷电獠牙", 90000060: "反击卡组",
  90000061: "传送吊坠",

  // 守卫
  107000000: "远袭者", 107000001: "粉碎者", 107000008: "滚木手",
};

const BUILDERS_HUT = 1000015, TOWN_HALL = 1000001, BUILDER_HALL = 1000034;

// 分类：builder（家乡建筑工人，含英雄）、lab、pets、bb（建筑大师基地 / 建筑大师）、starlab、other
const CAT = {
  builder: { emoji: "🔨", generic: "建筑升级", free: "建筑工人已空闲" },
  lab:     { emoji: "⚗️", generic: "实验室研究", free: "实验室已空闲" },
  pets:    { emoji: "🐾", generic: "战宠升级", free: "战宠小屋已空闲" },
  bb:      { emoji: "🛠️", generic: "建筑大师基地升级", free: "建筑大师已空闲" },
  starlab: { emoji: "🔭", generic: "星空实验室研究", free: "星空实验室已空闲" },
  other:   { emoji: "⏱️", generic: "升级", free: "计时已结束" },
};

// 对战状态的中文显示
const STATE_ZH = { preparation: "准备日", inWar: "战斗日", warEnded: "已结束" };

// ─────────────────────────────── 存储 ───────────────────────────────────

const NOTIF_PREFIX = "coc-tracker|";
const MAX_NOTIFS = 55; // iOS 每个应用最多保留 64 条待发通知

let fm, DIR, DB_PATH, NAMES_CACHE_PATH;
function initStorage() {
  fm = FileManager.local();
  DIR = fm.joinPath(fm.documentsDirectory(), "coc-tracker");
  if (!fm.fileExists(DIR)) fm.createDirectory(DIR, true);
  DB_PATH = fm.joinPath(DIR, "accounts.json");
  NAMES_CACHE_PATH = fm.joinPath(DIR, "names-cache.json");
  SETTINGS_PATH = fm.joinPath(DIR, "settings.json");
  WARS_PATH = fm.joinPath(DIR, "wars.json");
  initIcons();
}

function loadDB() {
  try {
    if (fm.fileExists(DB_PATH)) {
      const db = JSON.parse(fm.readString(DB_PATH));
      if (db && db.accounts) {
        // 旧版本没有存升级总时长：按上次同步时间估算。
        for (const a of Object.values(db.accounts))
          (a.items || []).forEach((it, i) => {
            // 旧版本把已改装建筑的升级归到了建筑大师基地下。
            if (it.gear && it.src === "buildings") { it.gear = false; it.geared = true; it.cat = "builder"; }
            if (!it.dur && a.lastExport) it.dur = Math.max(it.end - a.lastExport, knownDuration(it, it.end - a.lastExport));
            if (!it.uid) it.uid = `${it.id}_${it.to}_x${i}`;
          });
        return db;
      }
    }
  } catch (e) { /* fall through */ }
  return { accounts: {} };
}
function saveDB(db) { fm.writeString(DB_PATH, JSON.stringify(db)); }

let REMOTE_NAMES = {}, REMOTE_DURS = {}, REMOTE_ICONS = {}, REMOTE_SECT = {};
const CACHE_VERSION = 4;
function loadNameCache() {
  try {
    if (fm.fileExists(NAMES_CACHE_PATH)) {
      const c = JSON.parse(fm.readString(NAMES_CACHE_PATH));
      REMOTE_NAMES = c.names || {};
      REMOTE_DURS = c.durs || {};
      REMOTE_ICONS = c.icons || {};
      REMOTE_SECT = c.sect || {};
      return c;
    }
  } catch (e) { }
  return null;
}

// 尽力而为：每周最多从 ClashKing 刷新一次名称。
async function refreshRemoteNames() {
  const cache = loadNameCache();
  if (cache && cache.v === CACHE_VERSION && Date.now() - cache.fetched < 7 * 864e5) return;
  for (const url of REMOTE_NAME_URLS) {
    try {
      const req = new Request(url);
      req.timeoutInterval = 8;
      const data = await req.loadJSON();
      const names = {}, durs = {};
      REMOTE_ICONS = {}; REMOTE_SECT = {};
      collectNames(data, names, durs, 0, null);
      if (Object.keys(names).length > 50) {
        REMOTE_NAMES = names; REMOTE_DURS = durs;
        fm.writeString(NAMES_CACHE_PATH, JSON.stringify({ v: CACHE_VERSION, fetched: Date.now(), names, durs, icons: REMOTE_ICONS, sect: REMOTE_SECT }));
        return;
      }
    } catch (e) { /* try next / ignore */ }
  }
  // 记住这次失败，避免每次运行都重试。
  fm.writeString(NAMES_CACHE_PATH, JSON.stringify({ v: CACHE_VERSION, fetched: Date.now(), names: REMOTE_NAMES, durs: REMOTE_DURS, icons: REMOTE_ICONS, sect: REMOTE_SECT }));
}
function collectNames(node, out, durs, depth, sect) {
  if (!node || typeof node !== "object" || depth > 6) return;
  if (Array.isArray(node)) { for (const n of node) collectNames(n, out, durs, depth + 1, sect); return; }
  const id = Number(node._id ?? node.id);
  if (id > 999999 && typeof node.name === "string" && !out[id]) {
    out[id] = node.name;
    if (sect) REMOTE_SECT[id] = sect; // 游戏数据把这个物品归在哪个分类下
    // 数据中带的任意图片链接。
    for (const [k, v] of Object.entries(node))
      if (typeof v === "string" && /\.(webp|png)(\?|$)/i.test(v) && /icon|image|img|url/i.test(k)) { REMOTE_ICONS[id] = v; break; }
    // 每一级的升级时长（如果有），用于进度条。
    if (Array.isArray(node.levels)) {
      const m = {};
      node.levels.forEach((lv, i) => {
        if (!lv || typeof lv !== "object") return;
        const level = Number(lv.level ?? lv.lvl ?? i + 1);
        const k = Object.keys(lv).find(k => /(upgrade|build|research).*time/i.test(k) && typeof lv[k] === "number");
        if (k && lv[k] > 0) m[level] = lv[k];
      });
      if (Object.keys(m).length) durs[id] = m;
    }
  }
  for (const [k, v] of Object.entries(node))
    if (v && typeof v === "object") collectNames(v, out, durs, depth + 1, depth === 0 ? k : sect);
}

// 一次升级的总时长（毫秒），用于进度条。
function knownDuration(it, remaining) {
  const m = REMOTE_DURS[it.id];
  if (!m) return 0;
  const cands = [m[it.to], m[it.lvl]].filter(x => x > 0).map(x => x * 1000);
  const ok = cands.filter(d => d >= remaining - 60000).sort((a, b) => a - b);
  return ok[0] || 0;
}

// 英文原名：只用于图片地址，不用于显示。
function rawName(it) {
  return NAMES[it.id] || REMOTE_NAMES[it.id] || null;
}
// 显示名称：中文优先。
function itemName(it) {
  return NAMES_ZH[it.id] || NAMES[it.id] || REMOTE_NAMES[it.id] || CAT[it.cat].generic;
}
function itemLabel(it) {
  let s = `${itemName(it)} → ${it.to} 级`;
  if (it.gear) s = `${itemName(it)}（改装）`;
  if (it.sc) s = `${itemName(it)}（超级充能）`;
  return s;
}

// ─────────────────────────────── 解析 ───────────────────────────────────

function classify(key) {
  const k = String(key).toLowerCase();
  const bb = /2$/.test(k);
  if (/^(units|troops|spells|siege)/.test(k)) return bb ? "starlab" : "lab";
  if (/^pets/.test(k)) return "pets";
  if (/^(buildings|traps|heroes|walls|guardians)/.test(k)) return bb ? "bb" : "builder";
  return bb ? "bb" : "other";
}

// 如果文本不是部落冲突的村庄导出数据，返回 null。
function parseExport(text) {
  if (!text || typeof text !== "string") return null;
  const t = text.trim();
  if (!t.startsWith("{") || t.indexOf('"tag"') < 0) return null;
  let j;
  try { j = JSON.parse(t); } catch (e) { return null; }
  if (!j || typeof j !== "object" || typeof j.tag !== "string") return null;

  let ts = Number(j.timestamp);
  if (!ts) ts = Math.floor(Date.now() / 1000);
  if (ts > 1e12) ts = Math.floor(ts / 1000); // tolerate milliseconds

  const items = [];
  let huts = 0, th = null, bh = null;

  for (const [key, val] of Object.entries(j)) {
    if (!Array.isArray(val)) continue;
    const baseCat = classify(key);
    for (const row of val) {
      if (!row || typeof row !== "object") continue;
      const id = Number(row.data);
      const lvl = Number(row.lvl) || 0;
      if (key === "buildings") {
        if (id === BUILDERS_HUT) huts += row.timer ? 1 : (Number(row.cnt) || 1);
        if (id === TOWN_HALL) th = Math.max(th || 0, lvl);
      }
      if (key === "buildings2" && id === BUILDER_HALL) bh = Math.max(bh || 0, lvl);

      const timer = Number(row.timer);
      if (!timer || timer <= 0) continue;
      // "gear_up": 1 表示该建筑已经改装过（永久状态），这类建筑仍然可以被
      // 家乡的建筑工人正常升级。所以不能当作“正在改装”处理：
      // 导出数据无法可靠区分这两种情况。
      const geared = Object.keys(row).some(k => /gear/i.test(k) && row[k]);
      const gear = false;
      const sc = Object.keys(row).some(k => /supercharge/i.test(k) && row[k] !== undefined && row[k] !== null);
      const goblin = Object.keys(row).some(k => /goblin/i.test(k) && row[k]);
      const ht = Number(row.helper_timer) || 0;
      items.push({
        id, lvl, to: lvl + 1, src: key,
        cat: gear ? "bb" : baseCat,   // 改装使用建筑大师
        gear, geared, sc, goblin,
        raw: timer,                   // 正常速度下剩余的工作量（秒）
        helperAssigned: !!row.helper_recurrent || ht > 0,
        helperEnd: ht ? (ts + ht) * 1000 : null,
        end: (ts + timer) * 1000,
      });
    }
  }
  items.sort((a, b) => a.end - b.end);
  const seen = {};
  for (const it of items) { const k = `${it.id}_${it.to}`; seen[k] = (seen[k] || 0) + 1; it.uid = `${k}_${seen[k]}`; }

  // 导出时刻正在生效的加成：{ builder_boost: 剩余秒数, lab_boost: ... }
  const boosts = [], unknownBoosts = {};
  if (j.boosts && typeof j.boosts === "object")
    for (const [k, v] of Object.entries(j.boosts)) {
      const secs = Number(v);
      if (!(secs > 0)) continue;
      const kind = boostKind(k);
      if (kind) boosts.push({ kind, from: ts * 1000, to: (ts + secs) * 1000, key: k });
      else unknownBoosts[k] = secs;
    }
  // 助手：建筑工人学徒、实验助手、炼金术士（等级 + 共享冷却）
  const helpers = {};
  for (const h of Array.isArray(j.helpers) ? j.helpers : []) {
    const name = HELPER_IDS[Number(h.data)];
    if (!name) continue;
    helpers[name] = { lvl: Number(h.lvl) || 1, cooldownEnd: h.helper_cooldown ? (ts + Number(h.helper_cooldown)) * 1000 : null };
  }
  return { tag: j.tag.toUpperCase(), ts: ts * 1000, th, bh, huts, items, boosts, unknownBoosts, helpers };
}

// ─────────────────────────────── 账号 ──────────────────────────────────

function defaultName(acc) {
  const short = acc.tag.replace("#", "").slice(-4);
  return acc.th ? `TH${acc.th} · ${short}` : acc.tag;
}

// 名字是否由脚本自动生成（"TH18 · 0001" 这种，或早期直接用标签当名字）。
// 只有自动名会跟着大本营等级更新；手动改过名的一律不动。
function looksAutoName(name, tag) {
  if (!name) return true;
  if (name === tag) return true;
  const short = tag.replace("#", "").slice(-4).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  return new RegExp(`^TH\\d+\\s·\\s${short}$`).test(name);
}

function builderCount(acc) { return acc.builders || acc.huts || null; }

function activeAt(acc, cat, t) {
  return (acc.items || []).filter(i => i.cat === cat && i.end > t);
}

function orderedAccounts(db) {
  return Object.values(db.accounts).sort((a, b) =>
    (b.th || 0) - (a.th || 0) || (a.name || "").localeCompare(b.name || ""));
}

function findAccount(db, query) {
  if (!query) return null;
  const q = String(query).trim().toLowerCase();
  if (/^[1-9]$/.test(q)) return orderedAccounts(db)[Number(q) - 1] || null;
  const accs = orderedAccounts(db);
  const exact = accs.find(a =>
    (a.name || "").toLowerCase() === q || a.tag.toLowerCase() === q ||
    a.tag.toLowerCase() === "#" + q.replace("#", ""));
  if (exact) return exact;
  // 宽松匹配：忽略空格、点和符号，并允许只写名字的一部分
  // （"rrl8" 能找到 "TH18 · RRL8"，"demon claw" 能找到 "GIE DemonClaw"）。
  const norm = (s) => String(s || "").toLowerCase().replace(/[^a-z0-9]/g, "");
  const nq = norm(q);
  if (nq.length < 2) return null;
  return accs.find(a => norm(a.name) === nq || norm(a.gameName) === nq)
    || accs.find(a => norm(a.name).includes(nq) || norm(a.gameName).includes(nq)) || null;
}

// 导入导出文本。返回 {status: "new"|"updated"|"duplicate"|"invalid", acc}
async function importExport(text) {
  const p = parseExport(text);
  if (!p) return { status: "invalid" };
  const db = loadDB();
  const existing = db.accounts[p.tag];
  if (existing && existing.lastExport && existing.lastExport >= p.ts) {
    return { status: "duplicate", acc: existing };
  }
  const acc = existing || { tag: p.tag, name: null, builders: null };
  // 计算每项升级的完整时长（用于进度条）：
  // 优先用之前导出里已知的，其次用游戏数据，最后用第一次看到时的剩余时间。
  const prev = (existing && existing.items || []).map(x => ({ ...x }));
  for (const it of p.items) {
    const remaining = it.raw ? it.raw * 1000 : it.end - p.ts; // 正常速度下剩余的工作量
    const m = prev.find(q => !q._used && q.id === it.id && q.to === it.to && q.cat === it.cat);
    if (m) { m._used = true; it.dur = Math.max(m.dur || 0, knownDuration(it, remaining), remaining); }
    else { it.dur = Math.max(knownDuration(it, remaining), remaining); }
  }
  Object.assign(acc, {
    th: p.th ?? acc.th, bh: p.bh ?? acc.bh, huts: p.huts || acc.huts,
    items: p.items, lastExport: p.ts, updated: Date.now(),
    exportTs: p.ts, boostsExport: p.boosts, unknownBoosts: p.unknownBoosts, helpers: p.helpers,
    manualBoosts: [], // 从导出时间点起，以导出数据为准
  });
  recomputeEnds(acc);
  // 自动命名的账号跟着大本营等级走（升到 18 本后名字里的 TH17 要变成 TH18）；
  // 手动改过名的（nameAuto === false）保持原样。
  if (!acc.name || (acc.nameAuto !== false && looksAutoName(acc.name, acc.tag))) {
    acc.name = defaultName(acc);
    acc.nameAuto = true;
  }
  db.accounts[p.tag] = acc;
  saveDB(db);
  await rescheduleAll(db);
  return { status: existing ? "updated" : "new", acc };
}

// ───────────────────────────── 通知 ───────────────────────────────

function freeBuildersText(acc, t) {
  const total = builderCount(acc);
  const busy = activeAt(acc, "builder", t).length;
  if (!total) return busy ? `${busy} 名建筑工人仍在忙` : "全部建筑工人空闲";
  const free = Math.max(0, total - busy);
  return `${free} / ${total} 名建筑工人空闲`;
}

// 生成所有账号的通知列表（按账号、按分钟分组）。
function plannedNotifications(db, now) {
  const out = [];
  for (const acc of Object.values(db.accounts)) {
    const groups = new Map();
    for (const it of acc.items || []) {
      // 只跳过已经过期的。以前这里留了 30 秒余量，导入时刚好剩十几秒的升级
      // 会被整条丢掉，之后没人再触发排程，到点就静默了。
      if (it.end <= now) continue;
      const key = Math.round(it.end / 60000);
      if (!groups.has(key)) groups.set(key, []);
      groups.get(key).push(it);
    }
    for (const [key, its] of groups) {
      const end = Math.max(...its.map(i => i.end));
      let title, body;
      if (its.length === 1) {
        const it = its[0];
        title = `${acc.name}：${itemName(it)} 完成 ${CAT[it.cat].emoji}`;
        body = `${itemLabel(it)}，已完成。${CAT[it.cat].free}。`;
      } else {
        title = `${acc.name}：${its.length} 项升级完成`;
        body = its.map(i => `${CAT[i.cat].emoji} ${itemLabel(i)}`).join("\n");
      }
      if (its.some(i => i.cat === "builder")) body += `\n🔨 ${freeBuildersText(acc, end + 1)}`;
      out.push({ id: `${NOTIF_PREFIX}${acc.tag}|${key}`, thread: `coc-${acc.tag}`, title, body, end });
    }
  }
  out.sort((a, b) => a.end - b.end);
  return out.slice(0, MAX_NOTIFS);
}

// 增量对齐待发通知：只删多余的、只补缺失的，已经排好的不动。
// 以前是"全删再全排"，如果某次运行（导入、点开脚本、widget 刷新）正好落在
// 某项升级的触发时刻上，那条待发通知会被删掉，随后因为已经过期又不会重排，
// 结果就是房子建好了但一条通知都没有。
async function rescheduleAll(db) {
  const now = Date.now();
  const want = plannedNotifications(db, now);
  const pending = await Notification.allPending();
  const ours = pending.map(n => n.identifier).filter(id => id && id.startsWith(NOTIF_PREFIX));
  const wantIds = new Set(want.map(p => p.id));
  // 不再需要的删掉，但"触发时间就在刚才 5 分钟内"的先留着 —— 可能只是系统还没送达
  const stale = ours.filter(id => {
    if (wantIds.has(id)) return false;
    const at = Number(String(id).split("|").pop()) * 60000;
    const justFired = at <= now && at > now - 5 * 60000;
    return !justFired;
  });
  if (stale.length) await Notification.removePending(stale);
  const have = new Set(ours);
  for (const p of want) {
    if (have.has(p.id)) continue; // 已经排过，别重复排（会重置触发时间）
    const n = new Notification();
    n.identifier = p.id;
    n.threadIdentifier = p.thread;
    n.title = p.title;
    n.body = p.body;
    n.sound = "complete";
    n.openURL = CLASH_URL;
    n.setTriggerDate(new Date(p.end));
    await n.schedule();
  }
}

// widget 刷新时顺手对齐一次：iOS 重启、清缓存、超出 64 条上限之后，
// 靠这一句把丢掉的通知补回来。增量式，正常情况下一次也不删不补。
async function ensureNotifications(db) {
  try { await rescheduleAll(db); } catch (e) { }
}

async function notifyNow(title, body) {
  const n = new Notification();
  n.title = title; n.body = body; n.threadIdentifier = "coc-tracker-status";
  await n.schedule();
}

// ─────────────────────────────── 格式化 ────────────────────────────────

function fmtLeft(ms) {
  if (ms <= 0) return "已完成";
  const m = Math.ceil(ms / 60000);
  const d = Math.floor(m / 1440), h = Math.floor((m % 1440) / 60), mm = m % 60;
  if (d) return h ? `${d}天${h}小时` : `${d}天`;
  if (h) return mm ? `${h}小时${mm}分` : `${h}小时`;
  return `${mm}分`;
}

function fmtClock(ts) {
  const df = new DateFormatter();
  const d = new Date(ts), now = new Date();
  const sameDay = d.toDateString() === now.toDateString();
  df.dateFormat = sameDay ? "h:mm a" : "EEE h:mm a";
  return df.string(d);
}

function fmtAgo(ts) {
  const ms = Date.now() - ts;
  if (ms < 60000) return "刚刚";
  return fmtLeft(ms) + "前";
}

function summaryLine(acc, now) {
  const total = builderCount(acc);
  const b = activeAt(acc, "builder", now);
  const lab = activeAt(acc, "lab", now);
  let s = total ? `🔨 ${Math.max(0, total - b.length)}/${total} 空闲` : `🔨 ${b.length} 忙`;
  if (b.length) s += ` · 下个 ${fmtLeft(b[0].end - now)}`;
  s += lab.length ? ` · ⚗️ ${fmtLeft(lab[0].end - now)}` : " · ⚗️ 空闲";
  return s;
}

// ──────────────────────────────── 主题 ───────────────────────────────────
// 在菜单里选择默认主题（🎨 主题）。任何小组件都可以在参数中单独指定主题，
// 例如  1, clash   或   Main | mono

const C_ = (hex, a) => new Color(hex, a === undefined ? 1 : a);
const THEMES = {
  elixir: {
    name: "圣水之夜", style: "bar", shadow: true,
    bg: [C_("#2d1650"), C_("#120a22")], text: C_("#ffffff"), sub: C_("#e6dcff"), dim: C_("#9a8fb3"),
    accent: C_("#ffc94d"), free: C_("#56d364"), idle: C_("#ff9f43"),
    pillBg: C_("#ffffff", 0.12), pillText: C_("#e9dcff"), track: C_("#ffffff", 0.07),
    sec: { builder: C_("#ffc94d"), lab: C_("#ff7ad9"), pets: C_("#4fe3c1"), bb: C_("#8fb8ff") },
    fill: { builder: [C_("#b86a00"), C_("#f0a020")], lab: [C_("#a03cff"), C_("#ff5fd2")],
            pets: [C_("#12b39a"), C_("#5bf0d0")], bb: [C_("#2f6bff"), C_("#7fb2ff")] },
  },
  clash: {
    name: "部落经典", style: "bar", shadow: true, gloss: true, tiles: true, dot: true,
    bg: [C_("#56361f"), C_("#3b2415")], text: C_("#ffffff"), sub: C_("#fff4dc"), dim: C_("#c99a62"),
    accent: C_("#f6c544"), free: C_("#8fe060"), idle: C_("#ffb347"),
    pillBg: C_("#f2c03a"), pillText: C_("#4a2a0c"), track: C_("#2a190e"),
    sec: { builder: C_("#f6c544"), lab: C_("#f6c544"), pets: C_("#f6c544"), bb: C_("#f6c544") },
    fill: { default: [C_("#a6ec6a"), C_("#5fb52f")] },
  },
  royal: {
    name: "皇家金", style: "line", lineH: 4,
    bg: [C_("#2e3138"), C_("#1b1d22")], text: C_("#f3ead7"), sub: C_("#9c8c6a"), dim: C_("#8c8370"),
    accent: C_("#d4af37"), free: C_("#7ee787"), idle: C_("#f0883e"),
    pillBg: C_("#d4af37", 0.15), pillText: C_("#d4af37"), track: C_("#ffffff", 0.08),
    sec: { builder: C_("#d4af37"), lab: C_("#d4af37"), pets: C_("#d4af37"), bb: C_("#d4af37") },
    fill: { default: [C_("#a57b25"), C_("#f2d16b")] },
  },
  glass: {
    name: "液态玻璃", style: "bar",
    bg: [C_("#56565c"), C_("#2c2c30")], text: C_("#ffffff"), sub: C_("#ffffff", 0.8), dim: C_("#ffffff", 0.55),
    accent: C_("#ffd76a"), free: C_("#7ee787"), idle: C_("#ffb27a"),
    pillBg: C_("#ffffff", 0.16), pillText: C_("#ffffff"), track: C_("#ffffff", 0.08),
    sec: { builder: C_("#ffffff", 0.75), lab: C_("#ffffff", 0.75), pets: C_("#ffffff", 0.75), bb: C_("#ffffff", 0.75) },
    fill: { default: [C_("#ffffff", 0.16), C_("#ffffff", 0.34)] },
  },
  mono: {
    name: "极简单色", style: "line", lineH: 2, soonGreen: true,
    bg: [C_("#000000"), C_("#000000")], text: C_("#ffffff"), sub: C_("#6e6e73"), dim: C_("#5a5a5e"),
    accent: C_("#8e8e93"), free: C_("#34d058"), idle: C_("#ff9f0a"),
    pillBg: C_("#1c1c1e"), pillText: C_("#8e8e93"), track: C_("#1f1f22"),
    sec: { builder: C_("#8e8e93"), lab: C_("#8e8e93"), pets: C_("#8e8e93"), bb: C_("#8e8e93") },
    fill: { default: [C_("#ffffff"), C_("#ffffff")] },
  },
  graphite: {
    name: "石墨", style: "bar",
    bg: [C_("#1c1f26"), C_("#121418")], text: C_("#ffffff"), sub: C_("#c9d1d9"), dim: C_("#8b93a1"),
    accent: C_("#e3b341"), free: C_("#56d364"), idle: C_("#f0883e"),
    pillBg: C_("#2f343e"), pillText: C_("#c9d1d9"), track: C_("#2a2e37"),
    sec: { builder: C_("#e3b341"), lab: C_("#e3b341"), pets: C_("#e3b341"), bb: C_("#e3b341") },
    fill: { default: [C_("#2ea043"), C_("#2ea043")] },
  },
};
const THEME_ORDER = ["elixir", "clash", "royal", "glass", "mono", "graphite"];
let TH = THEMES.elixir; // 绘制时使用的当前主题

function findTheme(word) {
  const w = String(word || "").trim().toLowerCase().replace(/\s+/g, "");
  if (!w) return null;
  for (const k of THEME_ORDER) {
    const n = THEMES[k].name.toLowerCase().replace(/\s+/g, "");
    if (w === k || w === n || n.startsWith(w) && w.length >= 4) return k;
  }
  return null;
}

// 小组件参数 → { 账号查询, 主题键 }
function parseParam(param) {
  let acct = null, theme = null, prog = null;
  for (const part of String(param || "").split(/[,|]/)) {
    const p = part.trim();
    if (!p) continue;
    const t = findTheme(p), g = findProg(p);
    if (t) theme = t; else if (g) prog = g; else acct = p;
  }
  return { acct, theme, prog };
}

// ─────────────────────────────── 设置 ──────────────────────────────────
let SETTINGS_PATH;
function loadSettings() {
  try { if (fm.fileExists(SETTINGS_PATH)) return JSON.parse(fm.readString(SETTINGS_PATH)); } catch (e) { }
  return {};
}
function saveSettings(s) { fm.writeString(SETTINGS_PATH, JSON.stringify(s)); }

// ───────────────────────────────── 图标 ───────────────────────────────────
// 兵种 / 建筑图片来自 ClashKing 的免费素材库（assets.clashk.ing）。
// 同步时或从菜单下载，压缩后缓存在手机上。
const ICON_BASE = "https://assets.clashk.ing/";
let ICON_DIR, ICON_INDEX_PATH, ICON_INDEX = {};

function initIcons() {
  ICON_DIR = fm.joinPath(DIR, "icons");
  if (!fm.fileExists(ICON_DIR)) fm.createDirectory(ICON_DIR, true);
  ICON_INDEX_PATH = fm.joinPath(DIR, "icons.json");
  try { if (fm.fileExists(ICON_INDEX_PATH)) ICON_INDEX = JSON.parse(fm.readString(ICON_INDEX_PATH)); } catch (e) { ICON_INDEX = {}; }
}
function saveIconIndex() { fm.writeString(ICON_INDEX_PATH, JSON.stringify(ICON_INDEX)); }

function slug(name) {
  return name.toLowerCase().replace(/ /g, "_").replace(/\./g, "").replace(/\?/g, "").replace(/’/g, "").replace(/'/g, "");
}
const ICON_V = 3; // 提升版本号可重试之前的失败项
const UNIT_GROUPS = [4, 26, 28, 73]; // 兵种、法术、英雄、战宠：每个物品一张图
function isBuildingLike(it) { return !UNIT_GROUPS.includes(Math.floor(it.id / 1e6)); }
function iconKey(it) { return isBuildingLike(it) ? `${it.id}_${it.to}` : String(it.id); }

function iconCandidates(it) {
  const name = rawName(it);
  const out = [];
  const known = REMOTE_ICONS[it.id];
  if (known) out.push(/^https?:/.test(known) ? known : ICON_BASE + known.replace(/^\//, ""));
  if (!name) return out;
  const s = slug(name), s2 = slug(name.replace(/ Spell$/i, ""));
  // 按 ClashKing 自身数据里的分类文件夹（例如 "guardians"）。
  const sectPaths = [];
  const sect = REMOTE_SECT[it.id];
  if (sect) {
    for (const f of [...new Set([sect, sect.replace(/_/g, "-"), sect.toLowerCase()])]) {
      sectPaths.push(`${ICON_BASE}${f}/${s}/icon.webp`, `${ICON_BASE}${f}/${s}.webp`,
        `${ICON_BASE}${f}/${s}/level_${it.to}.webp`, `${ICON_BASE}${f}/home-village/${s}/icon.webp`,
        `${ICON_BASE}${f}/home-village/${s}/level_${it.to}.webp`, `${ICON_BASE}${f}/home-village/${s}.webp`);
    }
  }
  const group = Math.floor(it.id / 1e6);
  const bb = it.cat === "bb" || it.cat === "starlab";
  if (group === 1) {
    const v = bb ? "builder-base" : "home-village";
    out.push(`${ICON_BASE}buildings/${v}/${s}/level_${it.to}.webp`, `${ICON_BASE}buildings/${v}/${s}/level_${it.lvl || 1}.webp`,
             `${ICON_BASE}buildings/${v}/${s}/icon.webp`);
  } else if (group === 4) {
    out.push(`${ICON_BASE}troops/${s}/icon.webp`, `${ICON_BASE}troops/${s}.webp`);
  } else if (group === 26) {
    out.push(`${ICON_BASE}spells/${s}.webp`, `${ICON_BASE}spells/${s2}.webp`, `${ICON_BASE}spells/${s}/icon.webp`);
  } else if (group === 28) {
    out.push(`${ICON_BASE}heroes/${s}/icon.webp`, `${ICON_BASE}heroes/${s}.webp`, `${ICON_BASE}heroes/${s}/icon.png`);
  } else if (group === 73) {
    out.push(`${ICON_BASE}pets/${s}/icon.webp`, `${ICON_BASE}pets/${s}.webp`);
  } else if (group === 12) {
    const v = bb ? "builder-base" : "home-village";
    out.push(`${ICON_BASE}traps/${v}/${s}/level_${it.to}.webp`, `${ICON_BASE}traps/${v}/${s}/level_${it.lvl || 1}.webp`,
             `${ICON_BASE}traps/${v}/${s}/icon.webp`, `${ICON_BASE}traps/${s}.webp`);
  } else {
    // 较新的物品类型（例如守卫一类）：先试分类文件夹，再试常见目录。
    const v = bb ? "builder-base" : "home-village";
    out.push(...sectPaths);
    out.push(`${ICON_BASE}guardians/${s}/icon.webp`, `${ICON_BASE}guardians/${s}/level_${it.to}.webp`,
             `${ICON_BASE}guardians/${s}.webp`, `${ICON_BASE}buildings/${v}/${s}/level_${it.to}.webp`,
             `${ICON_BASE}buildings/${v}/${s}/icon.webp`, `${ICON_BASE}heroes/${s}/icon.webp`,
             `${ICON_BASE}troops/${s}/icon.webp`);
  }
  out.push(...sectPaths);
  return [...new Set(out)];
}

function iconPath(it) { return fm.joinPath(ICON_DIR, iconKey(it) + ".png"); }
function getIcon(it) {
  try { const p = iconPath(it); if (fm.fileExists(p)) return Image.fromFile(p); } catch (e) { }
  return null;
}

// 下载缺失的图标（每次运行最多 limit 次网络尝试）。返回一份报告。
async function ensureIcons(items, limit = 30, force = false) {
  const report = [];
  let tries = 0;
  for (const it of items) {
    const key = iconKey(it);
    const entry = ICON_INDEX[key];
    if (!force && fm.fileExists(iconPath(it))) { report.push({ it, ok: true, url: entry && entry.url, cached: true }); continue; }
    if (!force && entry && entry.fail && entry.v === ICON_V && Date.now() - entry.fail < 3 * 864e5) { report.push({ it, ok: false, tried: entry.tried || [] }); continue; }
    const tried = [];
    let ok = false;
    for (const url of iconCandidates(it)) {
      if (tries >= limit) break;
      tries++;
      tried.push(url.replace(ICON_BASE, ""));
      try {
        const req = new Request(url);
        req.timeoutInterval = 5;
        const data = await req.load();
        const code = req.response && req.response.statusCode;
        if (code && code !== 200) continue;
        const img = Image.fromData(data);
        if (!img || !img.size || img.size.width < 4) continue;
        const dc = new DrawContext();
        dc.size = new Size(72, 72); dc.opaque = false; dc.respectScreenScale = false;
        const s = Math.min(72 / img.size.width, 72 / img.size.height);
        const w = img.size.width * s, h = img.size.height * s;
        dc.drawImageInRect(img, new Rect((72 - w) / 2, (72 - h) / 2, w, h));
        fm.writeImage(iconPath(it), dc.getImage());
        ICON_INDEX[key] = { url };
        ok = true;
        report.push({ it, ok: true, url });
        break;
      } catch (e) { /* next candidate */ }
    }
    if (!ok) { ICON_INDEX[key] = { fail: Date.now(), v: ICON_V, tried }; report.push({ it, ok: false, tried }); }
  }
  saveIconIndex();
  return report;
}

// ──────────────────────────────── 小组件 ───────────────────────────────────
const SECTIONS = [
  { key: "builder", title: "建筑工人", cats: ["builder"] },
  { key: "lab",     title: "实验室",   cats: ["lab"] },
  { key: "pets",    title: "战宠",     cats: ["pets"] },
  { key: "bb",      title: "建筑大师基地", cats: ["bb", "starlab", "other"] },
];
const SEC_OF = { builder: "builder", lab: "lab", pets: "pets", bb: "bb", starlab: "bb", other: "bb" };

function shade(t) {
  if (!TH.shadow) return;
  t.shadowColor = new Color("#000000", 0.6);
  t.shadowRadius = 1.5;
  t.shadowOffset = new Point(0, 1);
}

function t2(stack, s, size, color, weight) {
  const t = stack.addText(String(s));
  t.font = weight === "bold" ? Font.boldSystemFont(size)
    : weight === "semibold" ? Font.semiboldSystemFont(size)
    : weight === "heavy" ? Font.heavySystemFont(size)
    : Font.mediumSystemFont(size);
  t.textColor = color || TH.text;
  t.lineLimit = 1;
  t.minimumScaleFactor = 0.6;
  return t;
}

function progressOf(it, now) {
  if (it.end <= now) return 1;
  if (!it.dur) return 0;
  return Math.max(0, Math.min(1, 1 - (it.end - now) / it.dur));
}

function fillColors(secKey) { return TH.fill[secKey] || TH.fill.default; }

function setBarFill(stack, p, colors) {
  const g = new LinearGradient();
  g.startPoint = new Point(0, 0.5);
  g.endPoint = new Point(1, 0.5);
  const q = Math.max(0, Math.min(1, p));
  // 颜色从 a→b 贯穿已填充部分，然后硬边过渡到轨道底色
  g.colors = [colors[0], colors[1], TH.track, TH.track];
  g.locations = [0, Math.max(q, 0.0001), Math.min(1, q + 0.001), 1];
  stack.backgroundGradient = g;
}

// 游戏风格的亮面进度条（部落经典主题），以图片形式绘制。
function glossBar(w, h, p, colors) {
  const dc = new DrawContext();
  dc.size = new Size(w, h); dc.opaque = false; dc.respectScreenScale = true;
  const r = h * 0.34;
  let path = new Path(); path.addRoundedRect(new Rect(0, 0, w, h), r, r);
  dc.addPath(path); dc.setFillColor(TH.track); dc.fillPath();
  if (p > 0) {
    const fw = Math.max(h * 0.9, w * p);
    path = new Path(); path.addRoundedRect(new Rect(0, 0, fw, h), r, r);
    dc.addPath(path); dc.setFillColor(colors[1]); dc.fillPath();
    path = new Path(); path.addRoundedRect(new Rect(1, 1, fw - 2, h * 0.5), r * 0.8, r * 0.8);
    dc.addPath(path); dc.setFillColor(colors[0]); dc.fillPath();
    path = new Path(); path.addRoundedRect(new Rect(r * 0.6, 2, Math.max(0, fw - r * 1.2), 2), 1, 1);
    dc.addPath(path); dc.setFillColor(new Color("#ffffff", 0.35)); dc.fillPath();
    path = new Path(); path.addRect(new Rect(1, h - 2, fw - 2, 1));
    dc.addPath(path); dc.setFillColor(new Color("#000000", 0.15)); dc.fillPath();
  }
  return dc.getImage();
}

function soon(it, now) { return TH.soonGreen && it.end > now && it.end - now < 36e5; }

// 实时倒计时："1:16:19"，超过一天显示 "1天 0:33:44"。
function addCountdown(stack, end, now, size, color) {
  const left = end - now;
  // 已到点：绝不能挂原生计时器。addDate 指向过去的时间时，RelativeDateTime
  // 会一路往上计（正计时），而且它不会自己停。
  if (left <= 0) { shade(t2(stack, "✓ 完成", size, TH.free, "heavy")); return end + 60000; }
  // 最后一分钟不挂计时器：widget 刷新被系统延后时，原生计时器会越过零点继续走。
  // 宁可显示静态提示，也不要出现负数或正计时。
  if (left < 60000) { shade(t2(stack, "即将完成", size, color || TH.text, "bold")); return end + 5000; }
  const days = Math.floor(left / 864e5);
  const target = end - days * 864e5;
  const r = target - now;
  let next = target;
  if (days > 0) {
    let pre = `${days}天 `;
    if (r < 6e5) pre += "0:0";
    else if (r < 36e5) { pre += "0:"; next = target - 6e5; }
    else next = target - 36e5;
    shade(t2(stack, pre, size, color || TH.text, "bold"));
  }
  const d = stack.addDate(new Date(target));
  d.applyTimerStyle();
  d.font = Font.boldMonospacedSystemFont(size);
  d.textColor = color || TH.text;
  d.leftAlignText();
  d.lineLimit = 1;
  d.minimumScaleFactor = 0.6;
  shade(d);
  return next;
}

function addIcon(parent, it, size) {
  const img = getIcon(it);
  if (img) {
    const im = parent.addImage(img);
    im.imageSize = new Size(size, size);
    im.cornerRadius = size * 0.22;
    parent.addSpacer(5);
  } else if (TH.tiles) {
    const tile = parent.addStack();
    tile.size = new Size(size, size); tile.cornerRadius = size * 0.28;
    tile.backgroundColor = C_("#d9a456"); tile.borderColor = C_("#3a2414"); tile.borderWidth = 1.5;
    tile.centerAlignContent();
    t2(tile, itemName(it)[0] || "?", size * 0.5, C_("#3a2414"), "heavy");
    parent.addSpacer(5);
  }
}

function addTimerCol(r, it, now, h, fs, timerW) {
  const tc = r.addStack();
  tc.layoutHorizontally();
  tc.centerAlignContent();
  tc.size = new Size(timerW, h);
  if (TH.dot && it.end > now) {
    const dot = tc.addStack(); dot.size = new Size(8, 8); dot.cornerRadius = 4;
    dot.backgroundColor = TH.accent; tc.addSpacer(4);
  }
  if (it.end <= now) { shade(t2(tc, "✓ 完成", fs, TH.free, "heavy")); tc.addSpacer(); return null; }
  return addCountdown(tc, it.end, now, fs, soon(it, now) ? TH.free : TH.text);
}

function nameAndLevel(r, it, fs) {
  if (it.goblin) { const g = r.addStack(); g.setPadding(0, 4, 0, 4); g.cornerRadius = 4; g.borderWidth = 1; g.borderColor = TH.free;
    t2(g, "哥布林", 7, TH.free, "heavy"); r.addSpacer(4); }
  let name = itemName(it);
  if (it.gear) name += "（改装）";
  if (it.sc) name += " ⚡";
  shade(t2(r, name, fs, TH.text, "bold"));
  r.addSpacer(4);
  shade(t2(r, `→ ${it.to}`, fs - 2, TH.sub, "semibold"));
  r.addSpacer();
}

// 单项升级，"bar" 样式：所有内容都在进度条内。
function barRow(parent, it, now, h, fs, timerW, rowW) {
  const r = parent.addStack();
  r.layoutHorizontally();
  r.centerAlignContent();
  r.size = new Size(0, h);
  r.cornerRadius = Math.round(h * 0.32);
  r.setPadding(0, 5, 0, 4);
  r.url = rowURL(it);
  const p = progressOf(it, now), colors = fillColors(SEC_OF[it.cat]);
  if (TH.gloss) r.backgroundImage = glossBar(rowW, h, p, colors);
  else setBarFill(r, p, colors);
  r.addSpacer(3);
  addIcon(r, it, h - 6);
  nameAndLevel(r, it, fs);
  return addTimerCol(r, it, now, h, fs, timerW);
}

// 单项升级，"line" 样式：文字行 + 下方细进度条。
function lineRow(parent, it, now, h, fs, timerW) {
  const v = parent.addStack();
  v.layoutVertically();
  v.url = rowURL(it);
  const r = v.addStack();
  r.layoutHorizontally();
  r.centerAlignContent();
  const textH = h - TH.lineH - 3;
  r.size = new Size(0, textH);
  addIcon(r, it, Math.min(textH, 16));
  nameAndLevel(r, it, fs);
  const rd = addTimerCol(r, it, now, textH, fs, timerW);
  v.addSpacer(2);
  const line = v.addStack();
  line.size = new Size(0, TH.lineH);
  line.cornerRadius = TH.lineH / 2;
  line.addSpacer();
  const colors = soon(it, now) || it.end <= now && TH.soonGreen ? [TH.free, TH.free] : fillColors(SEC_OF[it.cat]);
  setBarFill(line, progressOf(it, now), colors);
  return rd;
}

let CUR_ACC = null; // 正在绘制的账号（条目会链接到它的详情弹窗）
function rowURL(it) { return CUR_ACC ? detailURL(CUR_ACC, it) : CLASH_URL; }

function sectionHeader(parent, title, secKey, right, rightColor, fs, extras) {
  const h = parent.addStack();
  h.layoutHorizontally();
  h.centerAlignContent();
  shade(t2(h, title, fs, TH.sec[secKey] || TH.accent, "heavy"));
  h.addSpacer(6);
  if (extras) extras(h);
  h.addSpacer();
  if (right) shade(t2(h, right, fs - 1, rightColor || TH.dim, "semibold"));
}

function syncPill(parent, acc, fs) {
  const s = parent.addStack();
  s.layoutHorizontally();
  s.centerAlignContent();
  s.backgroundColor = TH.pillBg;
  s.cornerRadius = 9;
  s.setPadding(3, 8, 3, 8);
  s.url = URLScheme.forRunningScript() + "?action=sync";
  t2(s, `⟳ ${acc ? fmtAgoShort(acc.lastExport) : "同步"}`, fs, TH.pillText, "bold");
}

function fmtAgoShort(ts) {
  if (!ts) return "从未";
  const ms = Date.now() - ts;
  if (ms < 60000) return "刚刚";
  return fmtLeft(ms).split(" ")[0] + "前";
}

// iPad 小组件比 iPad 屏幕小得多，不能像 iPhone 那样按屏幕宽度计算尺寸。
// 尺寸（磅）按 iPad 短边计算。
function padWidgetSize(family) {
  const sc = Device.screenSize();
  const short = Math.min(sc.width, sc.height);
  const S = short >= 1000 ? 170 : short >= 820 ? 155 : short >= 800 ? 146 : 141;
  const M = Math.round(S * 2.2);
  if (family === "small") return { w: S, h: S };
  if (family === "medium") return { w: M, h: S };
  if (family === "extraLarge") return { w: Math.round(M * 2.1), h: M };
  return { w: M, h: M };
}

function widgetSize(family) {
  if (typeof Device.isPad === "function" && Device.isPad()) return padWidgetSize(family);
  const w = Device.screenSize().width;
  const W = Math.round(w * 0.86);
  if (family === "small") return { w: Math.round(w * 0.39), h: Math.round(w * 0.39) };
  if (family === "medium") return { w: W, h: Math.round(w * 0.39) };
  return { w: W, h: Math.round(w * 0.89) };
}

function builderStatusText(acc, now) {
  const busy = activeAt(acc, "builder", now).length;
  const total = builderCount(acc);
  if (!total) return { s: `${busy} 忙`, c: TH.dim };
  if (busy > total) { const g = busy - total; return { s: `${total}/${total} 忙 + ${g} 个哥布林`, c: TH.free }; }
  const free = total - busy;
  return free ? { s: `${free} 空闲 · ${busy}/${total} 忙`, c: TH.free } : { s: `${busy}/${total} 忙`, c: TH.dim };
}

// 单个账号的完整视图：每一项进行中的升级，按游戏里的分类分组。
function accountView(w, acc, now, family, pos, reserve = 0) {
  CUR_ACC = acc;
  const { w: W, h: Hfull } = widgetSize(family);
  const H = Hfull - 24 - 13 - reserve;
  const rowW = W - 24;
  const inSec = (s) => (acc.items || []).filter(i => s.cats.includes(i.cat)).sort((a, b) => a.end - b.end);
  const secs = SECTIONS.map(s => ({ ...s, items: inSec(s) }))
    .filter(s => s.items.length || s.key === "lab" || s.key === "builder");

  const totalRows = secs.reduce((n, s) => n + s.items.length, 0);
  const lineLike = PROG === "blocks" || (PROG === "bars" && TH.style === "line");
  const headerH = 22, secH = 15, gap = lineLike || PROG === "heat" ? 4 : 3;
  let rowH = Math.floor((H - headerH - 4 - secs.length * (secH + gap) - totalRows * gap) / Math.max(1, totalRows));
  const [minH, maxH] = lineLike ? [20, 30] : PROG === "heat" ? [20, 28] : PROG === "rings" ? [18, 30] : [16, 28];
  rowH = Math.max(minH, Math.min(maxH, rowH));
  const maxRows = Math.max(1, Math.floor((H - headerH - 4 - secs.length * (secH + gap)) / (rowH + gap)));
  const fs = Math.max(10, Math.min(13, Math.round((lineLike ? rowH - 8 : rowH) * 0.5)));
  const timerW = Math.round(fs * 7.4) + (TH.dot ? 12 : 0);

  const top = w.addStack();
  top.layoutHorizontally(); top.centerAlignContent();
  shade(t2(top, HEADING, 9, TH.dim, "heavy"));
  top.addSpacer();
  if (pos) shade(t2(top, pos, 9, TH.dim, "heavy"));
  w.addSpacer(2);

  const hd = w.addStack();
  hd.layoutHorizontally(); hd.centerAlignContent();
  shade(t2(hd, acc.name, 15, TH.text, "heavy"));
  if (!/TH\s?\d/i.test(acc.name)) { hd.addSpacer(6); shade(t2(hd, `TH${acc.th || "?"}`, 12, TH.accent, "heavy")); }
  hd.addSpacer();
  syncPill(hd, acc, 10);
  w.addSpacer(4);

  const avail = H - headerH - 4;
  if (PROG === "grid") return gridView(w, acc, now, rowW, avail);
  if (PROG === "tubes") return tubesView(w, acc, now, rowW, avail);
  if (PROG === "timeline") return timelineView(w, acc, now, rowW, avail);
  const rowFn = PROG === "rings" ? ringRow : PROG === "blocks" ? blocksRow : PROG === "heat" ? heatRow
    : TH.style === "line" ? lineRow : barRow;

  let shown = 0;
  const redraws = [];
  for (const s of secs) {
    if (shown >= maxRows) break;
    let right = null, rc = null;
    if (s.key === "builder") { const b = builderStatusText(acc, now); right = b.s; rc = b.c; }
    else if (s.key === "lab" && !activeAt(acc, "lab", now).length) { right = "空闲"; rc = TH.idle; }
    else if (s.key === "lab" && goblinCounts(acc, now).lab) { right = "+ 哥布林研究工人"; rc = TH.free; }
    sectionHeader(w, s.title, s.key, right, rc, 10, (h) => boostPills(h, acc, s.key, now, redraws));
    w.addSpacer(gap);
    for (const it of s.items) {
      if (shown >= maxRows) break;
      const rd = rowFn(w, it, now, rowH, fs, timerW, rowW);
      if (rd) redraws.push(rd);
      w.addSpacer(gap);
      shown++;
    }
  }
  if (shown < totalRows) t2(w, `还有 ${totalRows - shown} 项 — 点按小组件看完整列表`, 9, TH.dim);
  return redraws;
}

// 每个账号一块：下一项建筑工人 + 实验室。
function overviewView(w, accs, now, family) {
  const { h: Hfull } = widgetSize(family);
  const H = Hfull - 24;
  const n = Math.min(accs.length, 5);
  const big = family === "large" || family === "extraLarge";
  const hd = w.addStack(); hd.layoutHorizontally(); hd.centerAlignContent();
  shade(t2(hd, HEADING, 14, TH.text, "heavy"));
  hd.addSpacer();
  syncPill(hd, null, 10);
  w.addSpacer(4);
  const per = Math.floor((H - 24) / n);
  const rowH = Math.max(16, Math.min(big ? 30 : 24, big ? per - 26 : per - 4));
  const fs = Math.max(10, Math.min(12, Math.round(rowH * 0.52)));
  const redraws = [];
  for (const a of accs.slice(0, n)) {
    if (big) {
      const h = w.addStack(); h.layoutHorizontally(); h.centerAlignContent();
      shade(t2(h, a.name, 13, TH.text, "heavy")); h.addSpacer(5);
      if (!/TH\s?\d/i.test(a.name)) shade(t2(h, `TH${a.th || "?"}`, 10, TH.accent, "heavy"));
      h.addSpacer();
      const wr = warFor(a);
      if (wr) {
        shade(t2(h, wr.type === "cwl" ? "⚔️ 联赛 " : wr.type === "friendly" ? "🤝 " : "⚔️ ", 9.5, TH.accent, "heavy"));
        redraws.push(addCountdown(h, wr.state === "preparation" && wr.start > now ? wr.start : wr.end, now, 9.5, TH.accent));
        h.addSpacer(6);
      }
      const b = builderStatusText(a, now);
      shade(t2(h, b.s, 10, b.c, "semibold"));
      w.addSpacer(2);
    }
    const r = w.addStack(); r.layoutHorizontally(); r.centerAlignContent(); r.spacing = 6;
    if (!big) { const nm = r.addStack(); nm.size = new Size(78, rowH); nm.centerAlignContent(); shade(t2(nm, a.name, fs, TH.text, "heavy")); nm.addSpacer(); }
    for (const cat of ["builder", "lab"]) {
      const it = activeAt(a, cat, now)[0];
      const total = builderCount(a);
      const freeB = cat === "builder" && total && activeAt(a, "builder", now).length < total;
      const b = r.addStack(); b.layoutHorizontally(); b.centerAlignContent();
      b.size = new Size(0, rowH); b.cornerRadius = Math.round(rowH * 0.32); b.setPadding(0, 6, 0, 6);
      b.url = CLASH_URL;
      if (freeB || !it) {
        b.backgroundColor = TH.track;
        shade(t2(b, cat === "builder" ? "🔨 空闲" : "⚗️ 空闲", fs, cat === "builder" ? TH.free : TH.idle, "heavy"));
        b.addSpacer();
      } else {
        setBarFill(b, progressOf(it, now), fillColors(cat));
        addIcon(b, it, rowH - 6);
        redraws.push(addCountdown(b, it.end, now, fs));
      }
    }
    w.addSpacer(big ? 8 : 4);
  }
  return redraws;
}

function smallView(w, accs, now) {
  shade(t2(w, "下一个完成", 11, TH.accent, "heavy"));
  w.addSpacer(5);
  const all = [];
  for (const a of accs) for (const it of a.items || []) if (it.end > now) all.push({ a, it });
  all.sort((x, y) => x.it.end - y.it.end);
  if (!all.length) { t2(w, "暂无进行中的升级", 12, TH.dim); return []; }
  const redraws = [];
  for (const { a, it } of all.slice(0, 3)) {
    shade(t2(w, `${a.name} · ${itemName(it)}`, 10, TH.dim, "semibold"));
    const r = w.addStack(); r.layoutHorizontally(); r.centerAlignContent();
    r.size = new Size(0, 18); r.cornerRadius = 6; r.setPadding(0, 6, 0, 4);
    setBarFill(r, progressOf(it, now), fillColors(SEC_OF[it.cat]));
    redraws.push(addCountdown(r, it.end, now, 11));
    w.addSpacer(4);
  }
  return redraws;
}

function buildWidget(db, family, param, themeOverride, progOverride) {
  const { acct, theme, prog } = parseParam(param);
  const st = loadSettings();
  TH = THEMES[themeOverride || theme || st.theme || "elixir"] || THEMES.elixir;
  PROG = PROGRESS[progOverride || prog || st.progress] ? (progOverride || prog || st.progress) : "bars";

  const w = new ListWidget();
  const g = new LinearGradient();
  g.colors = TH.bg; g.locations = [0, 1];
  g.startPoint = new Point(0, 0); g.endPoint = new Point(1, 1);
  w.backgroundGradient = g;
  w.setPadding(12, 12, 12, 12);
  w.url = URLScheme.forRunningScript();
  const now = Date.now();
  const accs = orderedAccounts(db);

  if (!accs.length) {
    t2(w, "部落冲突 追踪器", 14, TH.accent, "heavy");
    w.addSpacer(4);
    const t = w.addText("还没有账号。\n在部落冲突中：设置 → 更多设置 → 数据导出 → 复制，然后关闭游戏。");
    t.font = Font.systemFont(11); t.textColor = TH.dim;
    return w;
  }

  // 只有一个账号：即使没有参数也显示它的完整视图。
  const single = findAccount(db, acct) || (accs.length === 1 && family !== "small" ? accs[0] : null);
  const badParam = acct && !findAccount(db, acct) && accs.length > 1;
  let redraws = [];

  if (String(family || "").startsWith("accessory")) {
    for (const a of (single ? [single] : accs).slice(0, family === "accessoryRectangular" ? 3 : 1)) {
      const total = builderCount(a), b = activeAt(a, "builder", now);
      const free = total ? Math.max(0, total - b.length) : 0;
      const r = w.addStack(); r.layoutHorizontally();
      t2(r, `${a.name} `, 12, Color.white(), "semibold");
      if (free) t2(r, `🔨 ${free} 空闲`, 12, Color.white(), "semibold");
      else if (b[0]) { t2(r, "🔨 ", 12, Color.white()); addCountdown(r, b[0].end, now, 12, Color.white()); }
    }
    return w;
  }

  if (single) {
    const i = accs.indexOf(single);
    const big = family === "large" || family === "extraLarge";
    const war = big ? warFor(single) : null;
    const hl = big ? helperLine(single, now) : null;
    redraws = accountView(w, single, now, family, accs.length > 1 ? `${i + 1}/${accs.length}` : "", (war ? 36 : 0) + (hl ? 22 : 0));
    w.addSpacer();
    if (hl) { const f = w.addStack(); f.layoutHorizontally(); shade(t2(f, hl, 8.5, TH.dim, "semibold")); f.addSpacer(); if (war) w.addSpacer(9); }
    if (war) redraws.push(warFooter(w, single, war, now, family));
  } else if (family === "small") redraws = smallView(w, accs, now);
  else redraws = overviewView(w, accs, now, family);
  if (badParam && !single) {
    w.addSpacer(4);
    const t = t2(w, `参数 "${acct}" 没有匹配到账号。请用 1–${accs.length} 或账号名称。`, 9, TH.idle, "semibold");
    t.lineLimit = 2;
  }

  w.addSpacer();
  // 兜底刷新从 15 分钟收紧到 5 分钟：倒计时用的是原生计时器，它不会自己停，
  // widget 迟迟不重绘就会越过零点走成正计时。刷得勤一点，越界窗口就小得多。
  let next = now + 5 * 60 * 1000;
  for (const a of accs) for (const it of a.items || []) if (it.end > now) next = Math.min(next, it.end + 5000);
  for (const rd of redraws) if (rd && rd > now) next = Math.min(next, rd + 1000);
  w.refreshAfterDate = new Date(next);
  return w;
}

// ─────────────────────────── 进度样式 ───────────────────────────────
// 在菜单里选择默认样式（📊 进度样式）。任何小组件都可以在参数中单独指定，
// 例如  1, rings   或   Main | clash | timeline
const PROGRESS = {
  bars: "进度条（跟随主题）", rings: "环形进度", grid: "方块网格", blocks: "分段方块",
  tubes: "圣水试管", timeline: "时间轴", heat: "热度条 + 百分比",
};
const PROG_ORDER = ["bars", "rings", "grid", "blocks", "tubes", "timeline", "heat"];
const PROG_ALIASES = { bar: "bars", ring: "rings", tile: "grid", tiles: "grid", block: "blocks", battery: "blocks",
  tube: "tubes", elixir: "tubes", gantt: "timeline", heatbar: "heat", percent: "heat" };
let PROG = "bars";

function findProg(word) {
  const w = String(word || "").trim().toLowerCase().replace(/[^a-z]/g, "");
  if (!w) return null;
  if (PROGRESS[w]) return w;
  if (PROG_ALIASES[w]) return PROG_ALIASES[w];
  for (const k of PROG_ORDER) if (w.length >= 4 && PROGRESS[k].toLowerCase().replace(/[^a-z]/g, "").startsWith(w)) return k;
  return null;
}

function secColor(it) { const c = fillColors(SEC_OF[it.cat]); return c[1]; }

function heatColor(p) {
  const a = [255, 120, 60], b = [255, 205, 70], c = [70, 210, 110];
  const [x, y, q] = p < 0.5 ? [a, b, p / 0.5] : [b, c, (p - 0.5) / 0.5];
  const h = x.map((v, i) => Math.round(v + (y[i] - v) * q).toString(16).padStart(2, "0")).join("");
  return new Color("#" + h);
}

// 倒计时分两行显示（用于窄空间）："1天" / "0:05:07"
function addCountdownV(parent, end, now, size, color) {
  const left = end - now;
  const center = (s) => { const h = parent.addStack(); h.layoutHorizontally(); h.addSpacer(); return h; };
  // 同上：到点或最后一分钟都不挂原生计时器，避免走成正计时
  if (left <= 0) { const h = center(); shade(t2(h, "✓ 完成", size, TH.free, "heavy")); h.addSpacer(); return end + 60000; }
  if (left < 60000) { const h = center(); shade(t2(h, "即将", size, color || TH.text, "bold")); h.addSpacer(); return end + 5000; }
  const days = Math.floor(left / 864e5);
  const target = end - days * 864e5;
  const r = target - now;
  let next = target;
  if (days > 0) { const h = center(); shade(t2(h, `${days}天`, size, color || TH.text, "bold")); h.addSpacer(); }
  const h = center();
  if (days > 0) {
    let pre = "";
    if (r < 6e5) pre = "0:0"; else if (r < 36e5) { pre = "0:"; next = target - 6e5; } else next = target - 36e5;
    if (pre) shade(t2(h, pre, size, color || TH.text, "bold"));
  }
  const d = h.addDate(new Date(target));
  d.applyTimerStyle(); d.font = Font.boldMonospacedSystemFont(size); d.textColor = color || TH.text;
  d.leftAlignText(); d.lineLimit = 1; d.minimumScaleFactor = 0.5; shade(d);
  h.addSpacer();
  return next;
}

// 环形进度以图片绘制，中间放物品图片（或首字方块）。
function ringImage(it, p, size, color) {
  const S = Math.round(size);
  const dc = new DrawContext();
  dc.size = new Size(S, S); dc.opaque = false; dc.respectScreenScale = true;
  const lw = Math.max(2.5, S * 0.1), r = (S - lw) / 2, cx = S / 2, cy = S / 2;
  const pt = (t) => { const a = -Math.PI / 2 + 2 * Math.PI * t; return new Point(cx + r * Math.cos(a), cy + r * Math.sin(a)); };
  const arc = (to, col) => {
    const n = Math.max(2, Math.ceil(72 * to)), pts = [];
    for (let i = 0; i <= n; i++) pts.push(pt(to * i / n));
    const path = new Path(); path.addLines(pts);
    dc.addPath(path); dc.setStrokeColor(col); dc.setLineWidth(lw); dc.strokePath();
  };
  arc(1, TH.track.alpha < 0.2 ? new Color(TH.track.hex, 0.18) : TH.track);
  if (p > 0.004) {
    arc(Math.min(1, p), color);
    dc.setFillColor(color);
    for (const t of [0, Math.min(1, p)]) { const q = pt(t); dc.fillEllipse(new Rect(q.x - lw / 2, q.y - lw / 2, lw, lw)); }
  }
  const inner = S - lw * 2 - S * 0.14, off = (S - inner) / 2;
  const img = getIcon(it);
  if (img) dc.drawImageInRect(img, new Rect(off, off, inner, inner));
  else {
    const path = new Path(); path.addRoundedRect(new Rect(off, off, inner, inner), inner * 0.25, inner * 0.25);
    dc.addPath(path); dc.setFillColor(color); dc.fillPath();
    dc.setFont(Font.heavySystemFont(inner * 0.5)); dc.setTextColor(new Color("#000000", 0.55)); dc.setTextAlignedCenter();
    dc.drawTextInRect(itemName(it)[0] || "?", new Rect(off, off + inner * 0.2, inner, inner));
  }
  return dc.getImage();
}

// A · 图片外一圈圆环，加百分比和倒计时
function ringRow(parent, it, now, h, fs, timerW) {
  const r = parent.addStack();
  r.layoutHorizontally(); r.centerAlignContent(); r.size = new Size(0, h); r.url = rowURL(it);
  const p = progressOf(it, now);
  const im = r.addImage(ringImage(it, p, h, secColor(it)));
  im.imageSize = new Size(h, h);
  r.addSpacer(6);
  nameAndLevel(r, it, fs);
  shade(t2(r, it.end <= now ? "" : `${Math.floor(p * 100)}%`, fs - 2, secColor(it), "heavy"));
  r.addSpacer(6);
  return addTimerCol(r, it, now, h, fs, timerW);
}

// C · 每行下方的电池式分段块
function blocksRow(parent, it, now, h, fs, timerW, rowW) {
  const v = parent.addStack(); v.layoutVertically(); v.url = rowURL(it);
  const textH = h - 8;
  const r = v.addStack(); r.layoutHorizontally(); r.centerAlignContent(); r.size = new Size(0, textH);
  addIcon(r, it, Math.min(textH, 15));
  nameAndLevel(r, it, fs);
  const rd = addTimerCol(r, it, now, textH, fs, timerW);
  v.addSpacer(2);
  const N = 12, gap = 2, pw = Math.floor((rowW - gap * (N - 1)) / N);
  const k = Math.round(progressOf(it, now) * N);
  const row = v.addStack(); row.layoutHorizontally(); row.spacing = gap;
  for (let i = 0; i < N; i++) {
    const b = row.addStack(); b.size = new Size(pw, 5); b.cornerRadius = 2;
    b.backgroundColor = i < k ? secColor(it) : (TH.track.alpha < 0.2 ? new Color(TH.track.hex, 0.12) : TH.track);
  }
  return rd;
}

// F · 颜色从橙到绿渐变，附百分比小胶囊
function heatRow(parent, it, now, h, fs, timerW, rowW) {
  const p = progressOf(it, now), col = heatColor(p);
  const v = parent.addStack(); v.layoutVertically(); v.url = rowURL(it);
  v.cornerRadius = 8; v.backgroundColor = TH.track.alpha < 0.2 ? new Color(TH.track.hex, 0.08) : TH.track;
  const r = v.addStack(); r.layoutHorizontally(); r.centerAlignContent(); r.size = new Size(rowW, h - 3); r.setPadding(0, 5, 0, 4);
  addIcon(r, it, Math.min(h - 9, 18));
  nameAndLevel(r, it, fs);
  const pill = r.addStack(); pill.backgroundColor = col; pill.cornerRadius = 5; pill.setPadding(1, 5, 1, 5);
  t2(pill, it.end <= now ? "100%" : `${Math.floor(p * 100)}%`, fs - 3, new Color("#111111"), "heavy");
  r.addSpacer(6);
  const rd = addTimerCol(r, it, now, h - 3, fs, timerW);
  const line = v.addStack(); line.size = new Size(rowW, 3);
  const g = new LinearGradient(); g.startPoint = new Point(0, 0.5); g.endPoint = new Point(1, 0.5);
  g.colors = [col, col, new Color("#000000", 0), new Color("#000000", 0)];
  g.locations = [0, Math.max(p, 0.0001), Math.min(1, p + 0.001), 1];
  line.backgroundGradient = g;
  return rd;
}

function centerRow(parent) { const h = parent.addStack(); h.layoutHorizontally(); h.addSpacer(); return h; }

// B · 带大圆环的方块网格
function gridView(w, acc, now, rowW, Havail) {
  const items = (acc.items || []).slice().sort((a, b) => a.end - b.end);
  const redraws = [];
  if (!items.length) { t2(w, "暂无进行中的升级", 12, TH.idle); return redraws; }
  const n = items.length, cols = n <= 8 ? 4 : n <= 15 ? 5 : 6, gap = 6;
  let rows = Math.ceil(n / cols);
  const tileW = Math.floor((rowW - gap * (cols - 1)) / cols);
  let tileH = Math.floor((Havail - gap * (rows - 1)) / rows);
  const maxRows = Math.max(1, Math.floor((Havail + gap) / (60 + gap)));
  if (rows > maxRows) { rows = maxRows; tileH = Math.floor((Havail - gap * (rows - 1)) / rows); }
  tileH = Math.min(tileH, tileW + 30);
  const ring = Math.max(22, Math.min(54, tileH - 32, tileW - 14));
  const fs = tileW < 66 ? 8 : 9;
  let shown = 0;
  for (let r = 0; r < rows; r++) {
    const line = w.addStack(); line.layoutHorizontally(); line.spacing = gap;
    for (let c = 0; c < cols; c++) {
      const it = items[r * cols + c];
      if (!it) break;
      const t = line.addStack(); t.layoutVertically(); t.size = new Size(tileW, tileH); t.cornerRadius = 12;
      t.backgroundColor = TH.track.alpha < 0.2 ? new Color(TH.track.hex, 0.07) : TH.track;
      t.setPadding(5, 2, 4, 2); t.url = rowURL(it);
      const top = centerRow(t);
      const im = top.addImage(ringImage(it, progressOf(it, now), ring, secColor(it)));
      im.imageSize = new Size(ring, ring); top.addSpacer();
      t.addSpacer(2);
      const nm = centerRow(t); const nt = shade(t2(nm, itemName(it), fs, TH.text, "bold")) || null; nm.addSpacer();
      if (it.end <= now) { const d = centerRow(t); shade(t2(d, "✓ 完成", fs, TH.free, "heavy")); d.addSpacer(); }
      else redraws.push(addCountdownV(t, it.end, now, fs, secColor(it)));
      shown++;
    }
    w.addSpacer(gap);
  }
  if (shown < n) t2(w, `还有 ${n - shown} 项 — 点按小组件看完整列表`, 9, TH.dim);
  return redraws;
}

// D · 会被注满的竖直试管
function tubesView(w, acc, now, rowW, Havail) {
  const all = (acc.items || []).slice().sort((a, b) => a.end - b.end);
  const builders = all.filter(i => i.cat === "builder"), others = all.filter(i => i.cat !== "builder");
  const redraws = [];
  const hd = w.addStack(); hd.layoutHorizontally(); hd.centerAlignContent();
  shade(t2(hd, "建筑工人 ", 10, TH.sec.builder || TH.accent, "heavy"));
  const b = builderStatusText(acc, now); shade(t2(hd, b.s, 9, b.c, "semibold"));
  hd.addSpacer();
  if (others.length) shade(t2(hd, "实验室 · 战宠 · 大本营", 9, TH.dim, "heavy"));
  w.addSpacer(4);
  const maxCols = Math.min(12, Math.floor(rowW / 28));
  const list = builders.concat(others).slice(0, maxCols);
  if (!list.length) { t2(w, "暂无进行中的升级", 12, TH.idle); return redraws; }
  const divider = builders.length && others.length && list.length > builders.length;
  const colW = Math.floor((rowW - (divider ? 9 : 0)) / list.length);
  const tubeW = Math.max(10, Math.min(20, colW - 10));
  const fs = colW < 34 ? 7.5 : 8.5;
  const tubeH = Math.max(50, Havail - 16 - 22 - 6 - 26 - 22);
  const row = w.addStack(); row.layoutHorizontally(); row.topAlignContent();
  list.forEach((it, i) => {
    if (divider && i === builders.length) {
      row.addSpacer(4); const d = row.addStack(); d.size = new Size(1, tubeH + 22); d.backgroundColor = new Color("#ffffff", 0.12); row.addSpacer(4);
    }
    const col = row.addStack(); col.layoutVertically(); col.size = new Size(colW, 0); col.url = rowURL(it);
    const ic = centerRow(col); addIcon(ic, it, Math.min(22, colW - 6)); ic.addSpacer();
    col.addSpacer(4);
    const tw = centerRow(col);
    const tube = tw.addStack(); tube.size = new Size(tubeW, tubeH); tube.cornerRadius = tubeW / 2;
    const p = progressOf(it, now), c = secColor(it);
    const g = new LinearGradient(); g.startPoint = new Point(0.5, 1); g.endPoint = new Point(0.5, 0);
    const track = TH.track.alpha < 0.2 ? new Color(TH.track.hex, 0.1) : TH.track;
    g.colors = [c, c, track, track]; g.locations = [0, Math.max(p, 0.0001), Math.min(1, p + 0.001), 1];
    tube.backgroundGradient = g; tw.addSpacer();
    col.addSpacer(4);
    if (it.end <= now) { const d = centerRow(col); shade(t2(d, "完成", fs, TH.free, "heavy")); d.addSpacer(); }
    else redraws.push(addCountdownV(col, it.end, now, fs, TH.text));
    const nm = centerRow(col); const nt = t2(nm, itemName(it), fs - 0.5, TH.dim, "semibold"); nt.lineLimit = 2; nt.centerAlignText(); nm.addSpacer();
  });
  if (all.length > list.length) { w.addSpacer(2); t2(w, `还有 ${all.length - list.length} 项 — 点按小组件看完整列表`, 9, TH.dim); }
  return redraws;
}

// E · 时间轴：所有升级放在同一根时钟上，按完成顺序排列
function timelineView(w, acc, now, rowW, Havail) {
  const items = (acc.items || []).filter(i => i.end > now).sort((a, b) => a.end - b.end);
  const redraws = [];
  shade(t2(w, "完成顺序", 10, TH.accent, "heavy"));
  w.addSpacer(3);
  if (!items.length) { t2(w, "暂无进行中的升级", 12, TH.idle); return redraws; }
  const spanDays = Math.max(1, Math.ceil((items[items.length - 1].end - now) / 864e5));
  const span = spanDays * 864e5;
  const labelW = 96, trackW = rowW - labelW - 4;
  const rowH = Math.max(16, Math.min(24, Math.floor((Havail - 34) / items.length) - 2));
  const maxRows = Math.max(1, Math.floor((Havail - 34) / (rowH + 2)));
  const fs = rowH < 19 ? 9.5 : 10.5;
  for (const it of items.slice(0, maxRows)) {
    const r = w.addStack(); r.layoutHorizontally(); r.centerAlignContent(); r.size = new Size(0, rowH); r.url = rowURL(it);
    const lab = r.addStack(); lab.layoutHorizontally(); lab.centerAlignContent(); lab.size = new Size(labelW, rowH);
    addIcon(lab, it, Math.min(14, rowH - 4)); shade(t2(lab, itemName(it), fs, TH.text, "bold")); lab.addSpacer();
    r.addSpacer(4);
    const tr = r.addStack(); tr.layoutHorizontally(); tr.centerAlignContent(); tr.size = new Size(trackW, rowH);
    const fw = Math.max(6, Math.round(trackW * Math.min(1, (it.end - now) / span)));
    const label = fmtLeft(it.end - now).split(" ")[0];
    const bar = tr.addStack(); bar.size = new Size(fw, Math.round(rowH * 0.5)); bar.cornerRadius = rowH * 0.25;
    bar.backgroundColor = secColor(it);
    if (trackW - fw > 30) { tr.addSpacer(4); shade(t2(tr, label, fs - 1, TH.sub, "bold")); }
    else { bar.layoutHorizontally(); bar.centerAlignContent(); bar.addSpacer(); t2(bar, label + " ", fs - 1.5, new Color("#111111"), "heavy"); }
    tr.addSpacer();
    w.addSpacer(2);
  }
  // 时间轴坐标
  const ax = w.addStack(); ax.layoutHorizontally(); ax.addSpacer(labelW + 4);
  const step = Math.max(1, Math.ceil(spanDays / 5)), segs = Math.ceil(spanDays / step);
  const segW = Math.floor(trackW * (step / spanDays));
  for (let i = 0; i < segs; i++) {
    const s = ax.addStack(); s.size = new Size(Math.min(segW, trackW - segW * i), 10);
    t2(s, i === 0 ? "现在" : `+${i * step}天`, 8, TH.dim, "semibold"); s.addSpacer();
  }
  if (items.length > maxRows) { w.addSpacer(2); t2(w, `还有 ${items.length - maxRows} 项 — 点按小组件看完整列表`, 9, TH.dim); }
  return redraws;
}

// ───────────────────────────────── 对战 ────────────────────────────────────
// 通过 ClashKing 的免费公共代理（无需密钥）从官方部落冲突 API 获取
// 部落信息与当前部落对战 / 部落对战联赛。普通部落对战需要部落对战记录公开。
const API_BASE = "https://proxy.clashk.ing/v1/";
const WAR_PREFIX = "coc-war|";
let WARS_PATH;

const encTag = (t) => encodeURIComponent(t.startsWith("#") ? t : "#" + t);
function cocTime(s) {
  const m = /^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})/.exec(s || "");
  return m ? Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6]) : null;
}

// 依次尝试的数据源：ClashKing 免费代理，然后（如果你填了）通过 RoyaleAPI 代理
// 使用你自己的官方 API 密钥（密钥需允许 IP 45.79.218.79）。
// 自己的密钥优先；ClashKing 超时后 30 分钟内跳过。
let CK_DOWN_UNTIL = 0;
function apiSources() {
  const st = loadSettings();
  const key = (st.apiKey || "").trim();
  const list = [];
  if (key) list.push({ base: "https://cocproxy.royaleapi.dev/v1/", key, name: "你的 API 密钥" });
  if (Date.now() > Math.max(CK_DOWN_UNTIL, st.ckDownUntil || 0)) list.push({ base: API_BASE, name: "ClashKing" });
  return list;
}
function markClashKingDown() {
  CK_DOWN_UNTIL = Date.now() + 30 * 60 * 1000;
  try { const st = loadSettings(); st.ckDownUntil = CK_DOWN_UNTIL; saveSettings(st); } catch (e) { }
}

async function apiGet(path) {
  let last = { error: "无可用数据源", reason: "ClashKing 近期没有响应，请添加备用密钥或 30 分钟后重试" };
  for (const src of apiSources()) {
    try {
      const r = new Request(src.base + path);
      r.timeoutInterval = 8;
      r.headers = src.key ? { Accept: "application/json", Authorization: "Bearer " + src.key } : { Accept: "application/json" };
      const raw = await r.loadString();
      const code = r.response && r.response.statusCode;
      let j = null;
      try { j = JSON.parse(raw); } catch (e) { }
      if ((!code || code === 200) && j && !j.reason) return j;
      last = { error: code || "返回异常", reason: (j && (j.reason || j.message)) || String(raw || "").slice(0, 90), via: src.name };
      if (src.key && code === 403 && j && j.reason === "accessDenied.invalidIp") last.reason = "密钥未放行 IP 45.79.218.79";
      // 这是游戏数据的真实答复：不存在 / 对战记录未公开。问别处也没用。
      if (code === 404 || (j && j.reason === "accessDenied")) return last;
    } catch (e) {
      last = { error: "网络错误", reason: String(e).slice(0, 90), via: src.name };
      if (src.name === "ClashKing") markClashKingDown();
    }
  }
  return last;
}

function loadWars() {
  try { if (fm.fileExists(WARS_PATH)) return JSON.parse(fm.readString(WARS_PATH)); } catch (e) { }
  return {};
}
function saveWars(w) { fm.writeString(WARS_PATH, JSON.stringify(w)); }

// 玩家 → 部落（名称、标签、徽章）。每 6 小时刷新一次。
async function refreshClan(acc, force) {
  if (!force && acc.clanChecked && Date.now() - acc.clanChecked < 6 * 36e5) return acc.clan;
  const p = await apiGet(`players/${encTag(acc.tag)}`);
  if (p.error) { acc.clanErr = `${p.error}${p.reason ? " · " + p.reason : ""}${p.via ? "（" + p.via + "）" : ""}`; return acc.clan; }
  acc.clanErr = null;
  acc.clanChecked = Date.now();
  acc.clan = p.clan ? { tag: p.clan.tag, name: p.clan.name, badge: p.clan.badgeUrls && p.clan.badgeUrls.small } : null;
  if (p.name) acc.gameName = p.name;
  return acc.clan;
}

// 部落友谊战使用下列准备时长之一；普通部落对战为 23 小时。
const FRIENDLY_PREP_MIN = [5, 15, 30, 60, 120, 240, 360, 480, 720, 960, 1200, 1440];
function warType(w, isLeague) {
  if (isLeague) return "cwl";
  const prep = (cocTime(w.startTime) - cocTime(w.preparationStartTime)) / 60000;
  return FRIENDLY_PREP_MIN.some(m => Math.abs(prep - m) < 1) ? "friendly" : "war";
}

function summarizeWar(w, type, clanTag) {
  const ours = w.clan && w.clan.tag === clanTag ? w.clan : w.opponent;
  const theirs = ours === w.clan ? w.opponent : w.clan;
  const members = {};
  for (const m of (ours && ours.members) || []) members[m.tag] = (m.attacks || []).length;
  return {
    type, state: w.state,
    prepStart: cocTime(w.preparationStartTime), start: cocTime(w.startTime), end: cocTime(w.endTime),
    ours: ours ? ours.name : "?", theirs: theirs ? theirs.name : "?",
    oursStars: ours ? ours.stars || 0 : 0, theirsStars: theirs ? theirs.stars || 0 : 0,
    perMember: w.attacksPerMember || 1, members,
  };
}

// 一个部落的当前对战：先查普通部落对战，再查联赛。
async function fetchWar(clanTag) {
  const out = { fetched: Date.now(), war: null, note: "" };
  const cw = await apiGet(`clans/${encTag(clanTag)}/currentwar`);
  if (!cw.error && (cw.state === "inWar" || cw.state === "preparation")) {
    out.war = summarizeWar(cw, warType(cw, false), clanTag);
    return out;
  }
  if (cw.error === 403 || cw.reason === "accessDenied") out.note = "对战记录未公开（仍会检查联赛）";
  else if (cw.error) out.note = `部落对战查询失败（${cw.error}${cw.reason ? " · " + cw.reason : ""}）`;
  const g = await apiGet(`clans/${encTag(clanTag)}/currentwar/leaguegroup`);
  if (g.error || !Array.isArray(g.rounds) || !(g.state === "inWar" || g.state === "preparation")) {
    if (g.error && g.error !== 404) out.note += ` · 联赛查询失败（${g.error}${g.reason ? " · " + g.reason : ""}）`;
    else if (!out.note) out.note = "不在部落对战中";
    return out;
  }
  let live = null, prep = null, calls = 0;
  for (const round of g.rounds.slice().reverse()) {
    const tags = (round.warTags || []).filter(t => t && t !== "#0");
    for (const t of tags) {
      if (calls++ > 20) break;
      const w = await apiGet(`clanwarleagues/wars/${encTag(t)}`);
      if (w.error || !w.clan || !w.opponent) continue;
      if (w.clan.tag !== clanTag && w.opponent.tag !== clanTag) continue;
      if (w.state === "inWar") live = w; else if (w.state === "preparation" && !prep) prep = w;
      break; // found our clan's war for this round
    }
    if (live) break;
  }
  const pick = live || prep;
  if (pick) out.war = summarizeWar(pick, "cwl", clanTag);
  else out.note = "联赛：当前没有进行中的轮次";
  return out;
}

// 刷新指定账号所属部落的对战数据（约 10 分钟缓存）。
async function refreshWars(accs, force) {
  const wars = loadWars();
  const done = new Set();
  for (const a of accs) {
    await refreshClan(a, force);
    if (!a.clan || done.has(a.clan.tag)) continue;
    done.add(a.clan.tag);
    const c = wars[a.clan.tag];
    if (!force && c && Date.now() - c.fetched < 10 * 60 * 1000) continue;
    wars[a.clan.tag] = await fetchWar(a.clan.tag);
  }
  saveWars(wars);
  return wars;
}

function warFor(acc, wars) {
  if (!acc.clan) return null;
  const c = (wars || loadWars())[acc.clan.tag];
  if (!c || !c.war) return null;
  const w = c.war, now = Date.now();
  if (w.end && w.end < now) return null;
  return w;
}
function attacksLeft(w, acc) {
  if (!w || !(acc.tag in w.members)) return null; // 不在出战名单里
  return Math.max(0, w.perMember - w.members[acc.tag]);
}
function warLabel(w) { return w.type === "cwl" ? "部落对战联赛" : w.type === "friendly" ? "部落友谊战" : "部落对战"; }

// 每场进行中的对战结束前 X 分钟提醒（每个部落一条）。
async function scheduleWarAlerts(db) {
  const mins = loadSettings().warAlert ?? 30;
  const pending = await Notification.allPending();
  const ours = pending.map(n => n.identifier).filter(id => id && id.startsWith(WAR_PREFIX));
  if (ours.length) await Notification.removePending(ours);
  if (!mins) return 0;
  const wars = loadWars(), now = Date.now();
  let n = 0;
  for (const [clanTag, c] of Object.entries(wars)) {
    const w = c && c.war;
    if (!w || !w.end) continue;
    const at = w.end - mins * 60000;
    if (at <= now + 30000) continue;
    const accs = orderedAccounts(db).filter(a => a.clan && a.clan.tag === clanTag);
    const left = accs.map(a => ({ a, l: attacksLeft(w, a) })).filter(x => x.l);
    const nt = new Notification();
    nt.identifier = `${WAR_PREFIX}${clanTag}|${w.end}`;
    nt.threadIdentifier = "coc-war";
    nt.title = `${w.type === "friendly" ? "🤝" : "⚔️"} ${warLabel(w)} 将在 ${mins >= 60 ? fmtLeft(mins * 60000) : mins + " 分钟"}后结束`;
    nt.body = `${w.ours} vs ${w.theirs} · ★ ${w.oursStars}–${w.theirsStars}` +
      (left.length ? `\n剩余进攻（上次检查）：${left.map(x => `${x.a.name} ${x.l}`).join("、")}` : "");
    nt.sound = "alert";
    nt.openURL = CLASH_URL;
    nt.setTriggerDate(new Date(at));
    await nt.schedule();
    n++;
  }
  return n;
}

// 账号小组件底部的横条：“⚔️ 部落对战联赛：我方 vs 对方” + 倒计时。
function warFooter(w, acc, war, now, family) {
  if (!war) return null;
  const prep = war.state === "preparation" && war.start > now;
  const box = w.addStack();
  box.layoutHorizontally(); box.centerAlignContent();
  box.size = new Size(0, 32);      // 完整宽度由下方的弹性占位撑开
  box.cornerRadius = 10;
  box.setPadding(0, 10, 0, 10);
  box.backgroundColor = TH.track.alpha < 0.2 ? new Color(TH.track.hex, 0.1) : TH.track;
  box.url = CLASH_URL;
  shade(t2(box, war.type === "friendly" ? "🤝" : "⚔️", 13)); box.addSpacer(6);
  const left = box.addStack(); left.layoutVertically();
  const l1 = left.addStack(); l1.layoutHorizontally();
  shade(t2(l1, `${warLabel(war)}${prep ? " · 准备日" : ""}`, 8.5, TH.accent, "heavy"));
  const al = attacksLeft(war, acc);
  if (al !== null && !prep) { l1.addSpacer(5); shade(t2(l1, al ? `剩 ${al} 次进攻` : "进攻已用完 ✓", 8.5, al ? TH.idle : TH.free, "heavy")); }
  const vs = t2(left, `${war.ours} vs ${war.theirs}`, 11, TH.text, "bold");
  vs.minimumScaleFactor = 0.55; shade(vs); // 部落名很长时缩小，而不是挤压计时
  box.addSpacer(); // 弹性：把整条撑满小组件宽度
  // 右侧一列：固定宽度，全部右对齐。
  const right = box.addStack(); right.layoutVertically(); right.size = new Size(100, 0);
  const r1 = right.addStack(); r1.layoutHorizontally(); r1.addSpacer();
  shade(t2(r1, prep ? "距开始" : `★ ${war.oursStars}–${war.theirsStars} · 距结束`, 8.5, TH.dim, "semibold"));
  const r2 = right.addStack(); r2.layoutHorizontally();
  const target = prep ? war.start : war.end, remain = target - now;
  // 已到点（准备日刚结束、对战刚开始的瞬间）别再挂计时器，否则会走成正计时
  if (remain <= 0) { r2.addSpacer(); shade(t2(r2, prep ? "即将开战" : "即将结束", 10, TH.accent, "bold")); return target + 30000; }
  if (remain < 60000) { r2.addSpacer(); shade(t2(r2, "即将", 11, TH.text, "bold")); return target + 5000; }
  if (remain >= 864e5) {
    r2.addSpacer();
    shade(t2(r2, fmtLeft(remain), 11, TH.text, "bold"));
    return target - Math.floor(remain / 864e5) * 864e5; // 降到一天以内时重绘
  }
  const d = r2.addDate(new Date(target));
  d.applyTimerStyle(); d.font = Font.boldMonospacedSystemFont(11); d.textColor = TH.text;
  d.rightAlignText(); d.lineLimit = 1; d.minimumScaleFactor = 0.7; shade(d);
  return target;
}

async function warSettingsFlow() {
  const opts = [0, 5, 10, 15, 30, 60, 120];
  const cur = loadSettings().warAlert ?? 30;
  const a = new Alert();
  a.title = "对战结束提醒";
  a.message = `在部落对战或部落对战联赛结束前收到提醒。\n当前：${cur ? "提前 " + cur + " 分钟" : "已关闭"}`;
  for (const m of opts) a.addAction(m ? (m >= 60 ? `提前 ${m / 60} 小时` : `提前 ${m} 分钟`) : "关闭");
  a.addAction("自定义…");
  a.addCancelAction("取消");
  const i = await a.presentSheet();
  if (i < 0) return;
  let mins = opts[i];
  if (i === opts.length) {
    const t = new Alert(); t.title = "提前多少分钟提醒";
    t.addTextField("例如 45", String(cur)); t.addAction("保存"); t.addCancelAction("取消");
    if ((await t.present()) < 0) return;
    mins = Math.max(0, parseInt(t.textFieldValue(0), 10) || 0);
  }
  const st = loadSettings(); st.warAlert = mins; saveSettings(st);
  await scheduleWarAlerts(loadDB());
}

async function apiKeyFlow() {
  const st = loadSettings();
  const a = new Alert();
  a.title = "备用 API 密钥（可选）";
  a.message = "只有在对战数据加载不出来时才需要。\n\n1. 登录 developer.clashofclans.com\n2. 创建密钥并填入这个 IP：45.79.218.79\n3. 复制密钥并粘贴到这里。";
  a.addTextField("粘贴密钥", st.apiKey || "");
  a.addAction("保存"); a.addDestructiveAction("删除密钥"); a.addCancelAction("取消");
  const i = await a.present();
  if (i < 0) return;
  st.apiKey = i === 0 ? a.textFieldValue(0).trim() : "";
  saveSettings(st);
}

async function warTestFlow() {
  const db = loadDB();
  const accs = orderedAccounts(db);
  if (!accs.length) { await info("没有可测试的内容", "请先同步一个账号。"); return; }
  CK_DOWN_UNTIL = 0; const st0 = loadSettings(); delete st0.ckDownUntil; saveSettings(st0);
  const wars = await refreshWars(accs, true);
  saveDB(db);
  const n = await scheduleWarAlerts(db);
  const t = new UITable(); t.showSeparators = true;
  const h = new UITableRow(); h.isHeader = true; h.height = 60;
  h.addText("对战状态检查", `已排程 ${n} 条对战提醒 · 截图发给 Claude`);
  t.addRow(h);
  for (const a of accs) {
    const r = new UITableRow(); r.height = 92;
    const c = a.clan ? wars[a.clan.tag] : null, w = warFor(a, wars);
    const line = !a.clan ? (a.clanErr ? `查询失败：${a.clanErr}` : "未加入部落")
      : w ? `${warLabel(w)} · ${STATE_ZH[w.state] || w.state} · ${w.ours} vs ${w.theirs} · ${fmtClock(w.end)} 结束`
      : `无进行中的对战 · ${c ? c.note : "未检查"}`;
    const cell = r.addText(`${a.name}${a.clan ? "  ·  " + a.clan.name : ""}`, line);
    cell.subtitleFont = Font.systemFont(11);
    t.addRow(r);
  }
  await t.present(false);
}

// ───────────────────────────── 加成与助手 ────────────────────────────
// 导出数据里存的是每项升级在正常速度下剩余的工作量（"timer"，秒）以及
// 导出时刻正在生效的加成（"boosts"：剩余秒数）。完成时间在这里通过模拟
// 速度随时间变化算出来。
//
// 速度按“附加倍率”叠加：建筑工人药水 10 倍（+9）、建筑工人大餐 2 倍（+1）
// → 同时生效为 11 倍。研究药水 24 倍（+23）、研究浓汤 4 倍（+3）→ 27 倍。
// 战宠药水 24 倍。建筑工人学徒 / 实验助手在 1 小时的会话期间提供 +N 级加成，
// 药水不会加速它们。
const BOOST_TYPES = {
  builderPotion: { name: "建筑工人药水", cat: "builder", extra: 9, emoji: "🧪", short: "药水" },
  builderBite:   { name: "建筑工人大餐", cat: "builder", extra: 1, emoji: "🍖", short: "大餐" },
  researchPotion:{ name: "研究药水", cat: "lab",    extra: 23, emoji: "⚗️", short: "药水" },
  studySoup:     { name: "研究浓汤", cat: "lab",     extra: 3, emoji: "🍲", short: "浓汤" },
  petPotion:     { name: "战宠药水", cat: "pets",    extra: 23, emoji: "🐾", short: "药水" },
};
const BOOST_ORDER = ["builderPotion", "builderBite", "researchPotion", "studySoup", "petPotion"];

// ClashKing 素材库里的真实药水 / 小食图标（缓存在手机上）。
const BOOST_ICON_PATHS = {
  builderPotion: ["magic_items/builder_potion.webp", "magic_items/builder_potion.png"],
  researchPotion: ["magic_items/research_potion.webp", "magic_items/research_potion.png"],
  petPotion: ["magic_items/pet_potion.webp", "magic_items/pet_potion.png"],
  builderBite: ["magic_items/builder_bite.webp", "magic_snacks/builder_bite.webp", "snacks/builder_bite.webp", "magic_items/snacks/builder_bite.webp"],
  studySoup: ["magic_items/study_soup.webp", "magic_snacks/study_soup.webp", "snacks/study_soup.webp", "magic_items/snacks/study_soup.webp"],
};
function boostIconPath(kind) { return fm.joinPath(ICON_DIR, `boost_${kind}.png`); }
function getBoostIcon(kind) {
  try { const p = boostIconPath(kind); if (fm.fileExists(p)) return Image.fromFile(p); } catch (e) { }
  return null;
}
async function ensureBoostIcons(force) {
  const report = [];
  for (const kind of BOOST_ORDER) {
    const key = `boost_${kind}`, entry = ICON_INDEX[key];
    if (!force && fm.fileExists(boostIconPath(kind))) { report.push({ kind, ok: true, url: entry && entry.url }); continue; }
    if (!force && entry && entry.fail && Date.now() - entry.fail < 3 * 864e5) { report.push({ kind, ok: false }); continue; }
    let ok = false;
    for (const rel of BOOST_ICON_PATHS[kind]) {
      try {
        const req = new Request(ICON_BASE + rel); req.timeoutInterval = 5;
        const data = await req.load();
        const code = req.response && req.response.statusCode;
        if (code && code !== 200) continue;
        const img = Image.fromData(data);
        if (!img || !img.size || img.size.width < 4) continue;
        const dc = new DrawContext(); dc.size = new Size(64, 64); dc.opaque = false; dc.respectScreenScale = false;
        const sc = Math.min(64 / img.size.width, 64 / img.size.height), w = img.size.width * sc, h = img.size.height * sc;
        dc.drawImageInRect(img, new Rect((64 - w) / 2, (64 - h) / 2, w, h));
        fm.writeImage(boostIconPath(kind), dc.getImage());
        ICON_INDEX[key] = { url: ICON_BASE + rel }; ok = true;
        report.push({ kind, ok: true, url: ICON_BASE + rel });
        break;
      } catch (e) { }
    }
    if (!ok) { ICON_INDEX[key] = { fail: Date.now() }; report.push({ kind, ok: false }); }
  }
  saveIconIndex();
  return report;
}
const HELPER_IDS = { 93000000: "apprentice", 93000001: "assistant", 93000002: "alchemist" };

// 导出数据 "boosts" 对象里的某个键对应哪种加成。
function boostKind(key) {
  const k = key.toLowerCase();
  if (/bite/.test(k) || /builder.*(snack|consum|food)/.test(k)) return "builderBite";
  if (/soup/.test(k) || /(lab|research).*(snack|consum|food)/.test(k)) return "studySoup";
  if (/^builder_?boost$/.test(k) || /builder.*potion/.test(k)) return "builderPotion";
  if (/^lab_?boost$/.test(k) || /(research|lab).*potion/.test(k)) return "researchPotion";
  if (/^pets?_?boost$/.test(k) || /pet.*potion/.test(k)) return "petPotion";
  return null;
}

// 一项升级属于哪个加成分支（家乡的改装使用建筑工人）。
function boostCat(it) {
  if (it.cat === "builder") return "builder";
  if (it.gear && it.src === "buildings") return "builder";
  if (it.cat === "lab") return "lab";
  if (it.cat === "pets") return "pets";
  return null;
}

function allBoosts(acc) { return (acc.boostsExport || []).concat(acc.manualBoosts || []); }
function activeBoosts(acc, cat, now) {
  return allBoosts(acc).filter(b => BOOST_TYPES[b.kind] && BOOST_TYPES[b.kind].cat === cat && b.to > now)
    .sort((a, b) => a.to - b.to);
}

function helperLevel(acc, it) {
  const h = acc.helpers || {};
  const c = boostCat(it);
  if (c === "builder") return (h.apprentice && h.apprentice.lvl) || 0;
  if (c === "lab") return (h.assistant && h.assistant.lvl) || 0;
  return 0;
}

// 给定导出时刻的未加速剩余工作量，算出一项升级的完成时间。
function boostedEnd(acc, it) {
  if (!it.raw || !acc.exportTs) return it.end;
  const t0 = acc.exportTs;
  const cat = boostCat(it);
  const iv = [];
  if (cat) for (const b of allBoosts(acc)) {
    const T = BOOST_TYPES[b.kind];
    if (!T || T.cat !== cat) continue;
    const from = Math.max(b.from, t0), to = b.to;
    if (to > from) iv.push({ from, to, extra: T.extra });
  }
  const lvl = helperLevel(acc, it);
  if (it.helperEnd && lvl && it.helperEnd > t0) iv.push({ from: t0, to: it.helperEnd, extra: lvl });
  let work = it.raw * 1000, t = t0;
  const marks = [...new Set(iv.flatMap(x => [x.from, x.to]).filter(x => x > t0))].sort((a, b) => a - b);
  for (const next of marks.concat([Infinity])) {
    const speed = 1 + iv.filter(x => x.from <= t && x.to > t).reduce((s, x) => s + x.extra, 0);
    const span = next - t;
    if (work <= speed * span) return Math.round(t + work / speed);
    work -= speed * span;
    t = next;
  }
  return it.end;
}

function recomputeEnds(acc) {
  for (const it of acc.items || []) {
    if (!it.raw) continue;
    it.rawEnd = acc.exportTs + it.raw * 1000;
    it.end = boostedEnd(acc, it);
  }
  (acc.items || []).sort((a, b) => a.end - b.end);
}

function fmtShort(ms) { return fmtLeft(ms).split(" ").slice(0, 2).join(" "); }

// 助手状态行："建筑工人学徒：野蛮人之王 · 实验助手：飞龙 59分 · 12小时后新工作日"
function helperLine(acc, now) {
  const h = acc.helpers;
  if (!h || (!h.apprentice && !h.assistant)) return null;
  const parts = [];
  const desc = (cat, label) => {
    const it = (acc.items || []).find(i => boostCat(i) === cat && i.helperAssigned && i.end > now);
    if (!it) return `${label} 空闲`;
    const working = it.helperEnd && it.helperEnd > now;
    return `${label}：${itemName(it)}${working ? " " + fmtShort(it.helperEnd - now) : ""}`;
  };
  if (h.apprentice) parts.push(desc("builder", "建筑工人学徒"));
  if (h.assistant) parts.push(desc("lab", "实验助手"));
  const cd = Math.max(...Object.values(h).map(x => x.cooldownEnd || 0));
  if (cd > now) parts.push(`${fmtShort(cd - now)} 后进入新工作日`);
  return parts.join(" · ");
}

// 哥布林建筑工人 / 哥布林研究工人：进行中的升级比常规建筑工人 / 一个实验室更多。
function goblinCounts(acc, now) {
  const total = builderCount(acc) || 0;
  const busy = activeAt(acc, "builder", now).length;
  const labs = activeAt(acc, "lab", now).length;
  return { builder: total ? Math.max(0, busy - total) : 0, lab: Math.max(0, labs - 1) };
}

// 分区标题旁的小胶囊：生效中的加成（或一个“+”用于添加）。
function boostPills(parent, acc, secKey, now, redraws) {
  const cat = secKey === "builder" ? "builder" : secKey === "lab" ? "lab" : secKey === "pets" ? "pets" : null;
  if (!cat) return;
  const act = activeBoosts(acc, cat, now);
  const mk = (txt, url, strong, kind) => {
    const p = parent.addStack(); p.layoutHorizontally(); p.centerAlignContent();
    p.setPadding(1, kind ? 4 : 6, 1, 6); p.cornerRadius = 7;
    p.backgroundColor = strong ? new Color(TH.accent.hex, 0.22) : (TH.track.alpha < 0.2 ? new Color(TH.track.hex, 0.12) : TH.track);
    p.url = url;
    const img = kind ? getBoostIcon(kind) : null;
    if (img) { const im = p.addImage(img); im.imageSize = new Size(13, 13); p.addSpacer(3); }
    else if (kind) txt = `${BOOST_TYPES[kind].emoji} ${txt}`;
    shade(t2(p, txt, 8.5, strong ? TH.accent : TH.dim, "heavy"));
    parent.addSpacer(4);
  };
  const base = URLScheme.forRunningScript();
  if (act.length) {
    for (const b of act) {
      const T = BOOST_TYPES[b.kind];
      mk(`${T.short} ${fmtShort(b.to - now)}`, `${base}?action=boosts`, true, b.kind);
      redraws.push(b.to);
    }
  } else {
    mk("+ 加成", `${base}?action=addboost&tag=${encodeURIComponent(acc.tag)}&cat=${cat}`, false);
  }
}

// ── 点按一项升级 → 详情弹窗 ──
function detailURL(acc, it) {
  return `${URLScheme.forRunningScript()}?action=detail&tag=${encodeURIComponent(acc.tag)}&uid=${encodeURIComponent(it.uid || "")}`;
}

function fmtDate(ts) {
  const df = new DateFormatter(); df.dateFormat = "EEE d MMM, HH:mm"; return df.string(new Date(ts));
}
function fmtHMS(ms) {
  if (ms <= 0) return "已完成";
  const s = Math.floor(ms / 1000), d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60), x = s % 60;
  const hms = `${h}:${String(m).padStart(2, "0")}:${String(x).padStart(2, "0")}`;
  return d ? `${d}天 ${hms}` : hms;
}

async function detailFlow(tag, uid) {
  const db = loadDB();
  const acc = db.accounts[tag];
  const it = acc && (acc.items || []).find(i => i.uid === uid);
  if (!it) { await info("未找到", "这项升级已经不在最新同步数据里了。"); return; }
  const now = Date.now(), cat = boostCat(it);
  const typeName = { builder: "建筑工人", lab: "实验室", pets: "战宠小屋", bb: it.gear ? "改装（建筑大师）" : "建筑大师基地", starlab: "星空实验室", other: "升级" }[it.cat] || "升级";
  const boosts = cat ? activeBoosts(acc, cat, now) : [];
  const lines = [
    `剩余时间：${fmtHMS(it.end - now)}`,
    `完成时间：${fmtDate(it.end)}`,
    `类型：${typeName}${it.goblin ? " · 哥布林" : ""}`,
    `加成：${boosts.length ? boosts.map(b => `${BOOST_TYPES[b.kind].name}（剩 ${fmtShort(b.to - now)}）`).join("、") : "无生效中的加成"}`,
  ];
  if (it.helperAssigned) {
    const who = cat === "lab" ? "实验助手" : "建筑工人学徒";
    lines.push(`${who}：${it.helperEnd && it.helperEnd > now ? `工作中，剩 ${fmtShort(it.helperEnd - now)}` : "已指派"}`);
  }
  if (it.rawEnd && Math.abs(it.rawEnd - it.end) > 60000) lines.push(`无加成时：${fmtDate(it.rawEnd)}`);
  lines.push(`导出于：${fmtDate(acc.lastExport)}`);
  const a = new Alert();
  a.title = `${itemName(it)} → ${it.to}`;
  a.message = lines.join("\n");
  a.addAction("打开游戏");
  a.addAction("全部计时");
  a.addCancelAction("关闭");
  const i = await a.present();
  if (i === 0) Safari.open(CLASH_URL);
  if (i === 1) await viewFlow();
}

// ── 菜单：添加 / 查看加成 ──
async function addBoostFlow(tagPre, catPre) {
  const db = loadDB();
  let acc = tagPre ? db.accounts[tagPre] : null;
  if (!acc) acc = await pickAccount(db, "为哪个账号添加加成？");
  if (!acc) return;
  const kinds = BOOST_ORDER.filter(k => !catPre || BOOST_TYPES[k].cat === catPre);
  const a = new Alert(); a.title = `添加加成 · ${acc.name}`;
  a.message = "用于你在上次导出之后才开始使用的药水或小食。";
  for (const k of kinds) a.addAction(`${BOOST_TYPES[k].emoji} ${BOOST_TYPES[k].name}`);
  a.addCancelAction("取消");
  const ki = await a.presentSheet(); if (ki < 0) return;
  const kind = kinds[ki];
  const n = new Alert(); n.title = `${BOOST_TYPES[kind].name} 用了几份？`;
  n.message = "同时使用多份只会延长持续时间（每份 1 小时），不会更快。";
  for (const c of [1, 2, 3, 4, 5]) n.addAction(String(c));
  n.addCancelAction("取消");
  const ci = await n.presentSheet(); if (ci < 0) return;
  const w = new Alert(); w.title = "什么时候开始使用的？";
  const ago = [0, 5, 10, 15, 30, 45];
  for (const m of ago) w.addAction(m ? `${m} 分钟前` : "刚刚");
  w.addAction("自定义…"); w.addCancelAction("取消");
  const wi = await w.presentSheet(); if (wi < 0) return;
  let mins = ago[wi];
  if (wi === ago.length) {
    const t = new Alert(); t.title = "多少分钟前开始使用的？"; t.addTextField("例如 20", "0");
    t.addAction("保存"); t.addCancelAction("取消");
    if ((await t.present()) < 0) return;
    mins = Math.max(0, parseInt(t.textFieldValue(0), 10) || 0);
  }
  const from = Date.now() - mins * 60000;
  const a2 = db.accounts[acc.tag];
  a2.manualBoosts = (a2.manualBoosts || []).filter(b => b.to > Date.now());
  a2.manualBoosts.push({ kind, from, to: from + (ci + 1) * 3600e3, manual: true });
  recomputeEnds(a2);
  saveDB(db);
  await rescheduleAll(db);
  await info("已添加加成", `${a2.name} 的${BOOST_TYPES[kind].name}：计时与提醒已更新。`);
}

async function boostsFlow() {
  while (true) {
    const db = loadDB(), now = Date.now();
    const rows = [];
    for (const acc of orderedAccounts(db))
      for (const b of allBoosts(acc)) if (b.to > now && BOOST_TYPES[b.kind]) rows.push({ acc, b });
    const t = new UITable(); t.showSeparators = true;
    const h = new UITableRow(); h.isHeader = true; h.height = 60;
    h.addText("生效中的加成", rows.length ? "点按手动添加的项目可删除" : "当前没有生效中的加成");
    t.addRow(h);
    let removed = false;
    for (const { acc, b } of rows) {
      const r = new UITableRow(); r.height = 56;
      const T = BOOST_TYPES[b.kind];
      const bi = getBoostIcon(b.kind);
      if (bi) { const c = r.addImage(bi); c.widthWeight = 12; }
      const tc = r.addText(`${bi ? "" : T.emoji + " "}${T.name} · ${acc.name}`, `还剩 ${fmtShort(b.to - now)} · ${b.manual ? "手动添加" : "来自导出"}`);
      tc.widthWeight = 88;
      if (b.manual) {
        r.dismissOnSelect = true;
        r.onSelect = () => {
          const a = db.accounts[acc.tag];
          a.manualBoosts = (a.manualBoosts || []).filter(x => x !== b && !(x.kind === b.kind && x.from === b.from));
          recomputeEnds(a); saveDB(db); removed = true;
        };
      }
      t.addRow(r);
    }
    const add = new UITableRow(); add.height = 50;
    add.addText("＋ 添加加成").titleColor = new Color("#0a84ff");
    add.dismissOnSelect = true;
    let wantAdd = false;
    add.onSelect = () => { wantAdd = true; };
    t.addRow(add);
    await t.present(false);
    if (removed) { await rescheduleAll(loadDB()); continue; }
    if (wantAdd) { await addBoostFlow(); continue; }
    return;
  }
}

// ──────────────────────────────── 应用内界面 ────────────────────────────────

async function pickAccount(db, title) {
  const accs = orderedAccounts(db);
  if (!accs.length) { await info("还没有账号", "请先在部落冲突中复制一份数据导出。"); return null; }
  const a = new Alert(); a.title = title;
  for (const acc of accs) a.addAction(`${acc.name}  (TH${acc.th || "?"} ${acc.tag})`);
  a.addCancelAction("取消");
  const i = await a.presentSheet();
  return i < 0 ? null : accs[i];
}

async function info(title, msg) {
  const a = new Alert(); a.title = title; a.message = msg || ""; a.addAction("好");
  await a.present();
}

async function renameFlow() {
  const db = loadDB();
  const acc = await pickAccount(db, "重命名哪个账号？");
  if (!acc) return;
  const a = new Alert(); a.title = `${acc.tag} 的名称`; a.message = `当前：${acc.name}`;
  const used = new Set(Object.values(db.accounts).map(x => x.name));
  const opts = NAME_SUGGESTIONS.filter(n => !used.has(n));
  for (const n of opts) a.addAction(n);
  a.addAction("手动输入…");
  a.addCancelAction("取消");
  const i = await a.presentSheet();
  if (i < 0) return;
  let name = opts[i];
  if (i === opts.length) {
    const t = new Alert(); t.title = "账号名称";
    t.addTextField("名称", acc.name); t.addAction("保存"); t.addCancelAction("取消");
    if ((await t.present()) < 0) return;
    name = t.textFieldValue(0).trim();
  }
  if (!name) return;
  db.accounts[acc.tag].name = name;
  db.accounts[acc.tag].nameAuto = false; // 手动命名，之后升级大本营也不再改动
  saveDB(db);
  await rescheduleAll(db);
  await info("已重命名", `${acc.tag} 现在叫“${name}”。`);
}

async function buildersFlow() {
  const db = loadDB();
  const acc = await pickAccount(db, "为哪个账号设置建筑工人数量？");
  if (!acc) return;
  const t = new Alert();
  t.title = `${acc.name} 的建筑工人`;
  t.message = `检测到 ${acc.huts || "?"} 座建筑工人小屋。如果你还有第 6 个建筑工人（B.O.B），请输入实际总数。留空则使用检测值。`;
  t.addTextField("例如 6", acc.builders ? String(acc.builders) : "");
  t.addAction("保存"); t.addCancelAction("取消");
  if ((await t.present()) < 0) return;
  const v = parseInt(t.textFieldValue(0), 10);
  db.accounts[acc.tag].builders = v > 0 ? v : null;
  saveDB(db);
  await rescheduleAll(db);
}

async function removeFlow() {
  const db = loadDB();
  const acc = await pickAccount(db, "移除哪个账号？");
  if (!acc) return;
  const c = new Alert(); c.title = `移除 ${acc.name}？`;
  c.message = "它的升级与提醒都会被删除。再次导入它的数据导出即可恢复。";
  c.addDestructiveAction("移除"); c.addCancelAction("取消");
  if ((await c.present()) < 0) return;
  delete db.accounts[acc.tag];
  saveDB(db);
  await rescheduleAll(db);
}

async function viewFlow() {
  const db = loadDB();
  const now = Date.now();
  const table = new UITable();
  table.showSeparators = true;
  const accs = orderedAccounts(db);
  if (!accs.length) {
    const r = new UITableRow(); r.addText("还没有账号", "在部落冲突中复制一份数据导出，然后运行本脚本。");
    r.height = 70; table.addRow(r);
  }
  for (const a of accs) {
    const h = new UITableRow();
    h.isHeader = true; h.height = 64;
    h.backgroundColor = new Color("#1d2740");
    // 名字里已经带 TH 等级时不再重复显示（自动名形如 "TH18 · 0001"）
    const thTag = /TH\s?\d/i.test(a.name) ? "" : `  ·  TH${a.th || "?"}`;
    const hc = h.addText(`${a.name}${thTag}`, `${summaryLine(a, now)}\n导出：${fmtAgo(a.lastExport)}`);
    hc.titleColor = new Color("#e3b341"); hc.subtitleColor = Color.white();
    hc.titleFont = Font.boldSystemFont(16); hc.subtitleFont = Font.systemFont(12);
    table.addRow(h);
    const active = (a.items || []).filter(i => i.end > now);
    if (!active.length) {
      const r = new UITableRow(); r.addText("暂无进行中的升级").titleColor = new Color("#f0883e"); table.addRow(r);
    }
    for (const it of active) {
      const r = new UITableRow(); r.height = 52;
      const left = r.addText(`${CAT[it.cat].emoji}  ${itemLabel(it)}`);
      left.widthWeight = 65; left.titleFont = Font.systemFont(14);
      const right = r.addText(fmtLeft(it.end - now), fmtClock(it.end));
      right.widthWeight = 35; right.rightAligned();
      right.titleFont = Font.semiboldSystemFont(14); right.subtitleFont = Font.systemFont(11);
      table.addRow(r);
    }
  }
  await table.present(false);
}

async function themeFlow() {
  const a = new Alert();
  a.title = "默认主题";
  a.message = "所有没有单独指定主题的小组件都会使用它。\n要为某个小组件换主题，请在小组件参数里填写，例如  2, clash";
  for (const k of THEME_ORDER) a.addAction(THEMES[k].name);
  a.addCancelAction("取消");
  const i = await a.presentSheet();
  if (i < 0) return;
  const st = loadSettings(); st.theme = THEME_ORDER[i]; saveSettings(st);
  const db = loadDB();
  const acc = orderedAccounts(db)[0];
  await buildWidget(db, "large", acc ? acc.tag : null).presentLarge();
}

async function progressFlow() {
  const a = new Alert();
  a.title = "进度样式";
  a.message = "所有没有单独指定样式的小组件都会使用它。\n要为某个小组件换样式，请在小组件参数里填写，例如  2, rings";
  for (const k of PROG_ORDER) a.addAction(PROGRESS[k]);
  a.addCancelAction("取消");
  const i = await a.presentSheet();
  if (i < 0) return;
  const st = loadSettings(); st.progress = PROG_ORDER[i]; saveSettings(st);
  const db = loadDB();
  const acc = orderedAccounts(db)[0];
  await buildWidget(db, "large", acc ? acc.tag : null).presentLarge();
}

async function iconTestFlow() {
  const db = loadDB();
  await refreshRemoteNames().catch(() => {});
  const items = [];
  const seen = new Set();
  for (const a of orderedAccounts(db)) for (const it of a.items || []) {
    if (seen.has(iconKey(it))) continue; seen.add(iconKey(it)); items.push(it);
  }
  if (!items.length) { await info("没有可测试的内容", "请先同步一个账号。"); return; }
  const report = await ensureIcons(items, 200, true);
  const boostRep = await ensureBoostIcons(true);
  const okN = report.filter(r => r.ok).length;
  const t = new UITable(); t.showSeparators = true;
  const h = new UITableRow(); h.isHeader = true; h.height = 60;
  h.addText(`图标：找到 ${okN} / ${report.length} · 药水与小食：找到 ${boostRep.filter(r => r.ok).length} / ${boostRep.length}`, "截图后发给 Claude");
  t.addRow(h);
  for (const r of boostRep) {
    const row = new UITableRow(); row.height = 56;
    const img = r.ok ? getBoostIcon(r.kind) : null;
    if (img) { const c = row.addImage(img); c.widthWeight = 12; }
    else { const c = row.addText("✕"); c.widthWeight = 12; c.titleColor = new Color("#f85149"); }
    const c2 = row.addText(BOOST_TYPES[r.kind].name, r.ok ? (r.url || "").replace(ICON_BASE, "") : "未找到 — 改用表情显示");
    c2.widthWeight = 88; c2.subtitleFont = Font.systemFont(10);
    t.addRow(row);
  }
  for (const r of report) {
    const row = new UITableRow(); row.height = r.ok ? 56 : 92;
    const img = r.ok ? getIcon(r.it) : null;
    if (img) { const c = row.addImage(img); c.widthWeight = 12; }
    else { const c = row.addText("✕"); c.widthWeight = 12; c.titleColor = new Color("#f85149"); }
    const c2 = row.addText(itemName(r.it) + (isBuildingLike(r.it) ? `（${r.it.to} 级）` : ""),
      r.ok ? (r.url || "").replace(ICON_BASE, "")
           : `未找到 · id ${r.it.id} · ${REMOTE_SECT[r.it.id] || "无分类"} · 试过 ${(r.tried || []).length} 个：${(r.tried || []).slice(0, 3).join(", ")}`);
    c2.widthWeight = 88; c2.subtitleFont = Font.systemFont(10);
    t.addRow(row);
  }
  await t.present(false);
}

async function menu(importMsg) {
  while (true) {
    const db = loadDB();
    const n = Object.keys(db.accounts).length;
    const a = new Alert();
    a.title = "部落冲突 升级追踪器";
    a.message = (importMsg ? importMsg + "\n\n" : "") + `已追踪 ${n} 个账号。`;
    importMsg = null;
    const actions = [
      ["📋 查看全部升级", viewFlow],
      ["⚗️ 添加加成（药水 / 小食）", () => addBoostFlow()],
      ["⏱️ 生效中的加成", boostsFlow],
      ["✏️ 重命名账号", renameFlow],
      ["🔨 设置建筑工人数量", buildersFlow],
      ["🖼️ 预览小组件", async () => {
        const db = loadDB();
        const acc = await pickAccount(db, "预览哪个小组件？");
        if (acc) await buildWidget(db, "large", acc.tag).presentLarge();
      }],
      ["🖼️ 预览总览小组件", async () => { await buildWidget(loadDB(), "large").presentLarge(); }],
      [`🎨 主题：${THEMES[loadSettings().theme || "elixir"].name}`, themeFlow],
      [`📊 进度样式：${PROGRESS[loadSettings().progress] ? PROGRESS[loadSettings().progress] : PROGRESS.bars}`, progressFlow],
      [`⚔️ 对战提醒：${(loadSettings().warAlert ?? 30) ? "提前 " + (loadSettings().warAlert ?? 30) + " 分钟" : "已关闭"}`, warSettingsFlow],
      ["🧪 测试对战数据", warTestFlow],
      [`🔑 备用 API 密钥：${(loadSettings().apiKey || "").trim() ? "已填写" : "未填写"}`, apiKeyFlow],
      ["🧪 测试图标（ClashKing）", iconTestFlow],
      ["🔔 发送一条测试通知", async () => { await notifyNow("部落冲突 追踪器", "通知工作正常 ✅"); }],
      ["🗑️ 移除账号", removeFlow],
    ];
    for (const [label] of actions) a.addAction(label);
    a.addCancelAction("完成");
    const i = await a.presentSheet();
    if (i < 0) return;
    await actions[i][1]();
  }
}

function importMessage(res) {
  const a = res.acc;
  if (res.status === "invalid") return null;
  if (res.status === "duplicate") return `剪贴板中 ${a.name} 的导出数据已经导入过了。`;
  const now = Date.now();
  const extra = res.status === "new" ? "\n新账号 — 可以用“重命名”给它起个名字。" : "";
  const running = (a.items || []).filter(i => i.end > now).length;
  const nb = (a.boostsExport || []).length;
  return `✅ ${a.name} 已更新（${running} 项升级进行中）` +
    (nb ? `\n检测到 ${nb} 项生效中的加成：${a.boostsExport.map(b => BOOST_TYPES[b.kind].name).join("、")}` : "") +
    `\n${summaryLine(a, now)}${extra}`;
}

// ───────────────────────────────── 主流程 ────────────────────────────────────

async function main() {
  initStorage();
  loadNameCache();

  if (config.runsInWidget) {
    const db = loadDB();
    try {
      const { acct } = parseParam(args.widgetParameter);
      const one = findAccount(db, acct);
      await refreshWars(one ? [one] : orderedAccounts(db), false);
      saveDB(db);
      await scheduleWarAlerts(db);
      // 升级提醒被系统清掉时，这里补回来（以前只在导入时才排，清掉就再也没有了）
      await ensureNotifications(db);
    } catch (e) { }
    // 每次刷新补几张缺失的图片（后台同步进来的新升级）。
    try {
      const { acct } = parseParam(args.widgetParameter);
      const one = findAccount(db, acct);
      const items = (one ? [one] : orderedAccounts(db)).flatMap(a => a.items || []);
      await ensureIcons(items, 4);
      await ensureBoostIcons(false);
    } catch (e) { }
    const w = buildWidget(db, config.widgetFamily, args.widgetParameter);
    Script.setWidget(w);
    Script.complete();
    return;
  }

  // 读取导出数据：先看快捷指令输入，再看剪贴板。
  let input = args.shortcutParameter;
  if (input && typeof input !== "string") input = Array.isArray(input) ? input.join("\n") : JSON.stringify(input);
  let text = input || null;
  if (!parseExport(text || "")) {
    try { text = Pasteboard.paste(); } catch (e) { text = null; }
  }

  // 大文件下载只在应用打开时做：快捷指令自动化在后台运行，内存和时间都很紧张，
  // iOS 会在它失败一次之后暂停它。
  if (config.runsInApp) await refreshRemoteNames().catch(() => {});
  const res = await importExport(text || "");
  const msg = importMessage(res);


  const qp = args.queryParameters || {};
  if (config.runsInApp && qp.action === "detail") {
    await detailFlow(qp.tag, qp.uid);
  } else if (config.runsInApp && qp.action === "addboost") {
    await addBoostFlow(qp.tag, qp.cat);
  } else if (config.runsInApp && qp.action === "boosts") {
    await boostsFlow();
  } else if (config.runsInApp && qp.action === "sync") {
    // 从小组件的 ⟳ 胶囊打开的：只同步一下并给出提示。
    await info(msg ? "部落冲突 同步" : "没有需要同步的新数据",
      msg || "请先复制一份最新的数据导出：\n部落冲突 → 设置 → 更多设置 → 数据导出 → 复制");
  } else if (config.runsInApp) {
    await menu(msg);
  } else {
    // 后台运行（快捷指令自动化）
    if (CONFIRM_IMPORT && (res.status === "new" || res.status === "updated")) {
      await notifyNow(`✅ ${res.acc.name} 已同步`, summaryLine(res.acc, Date.now()));
    }
    Script.setShortcutOutput(msg || "剪贴板里没有新的部落冲突导出数据。");
    // 保持后台运行时间短：对战数据和图片交给小组件与打开应用时去取。
    Script.complete();
    return;
  }
  // 最后再补缺失的兵种图片，避免拖慢提醒的排程。
  if (res.status === "new" || res.status === "updated") {
    try {
      const db = loadDB();
      await refreshWars(orderedAccounts(db), false);
      saveDB(db);
      await scheduleWarAlerts(db);
    } catch (e) { }
    try { await ensureIcons(res.acc.items || [], config.runsInApp ? 25 : 10); } catch (e) { }
    try { await ensureBoostIcons(false); } catch (e) { }
  }
  Script.complete();
}

if (typeof module !== "undefined" && module.exports && typeof config === "undefined") {
  // 由测试脚本加载 — 导出内部函数，不执行。
  module.exports = { parseExport, plannedNotifications, fmtLeft, classify, itemLabel, buildWidget, importExport, initStorage, loadDB };
} else {
  await main();
}
