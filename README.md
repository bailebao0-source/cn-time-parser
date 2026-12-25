# cn-time-parser

把中文时间短语解析成确切的日期时间。一个用 [MoonBit](https://www.moonbitlang.com) 写的零依赖小库 + 命令行工具。

Turn Chinese natural-language time expressions such as `明天下午三点半`, `下周三` or `3小时后` into exact datetimes. Pure MoonBit, no dependencies beyond `core`.

```text
$ cn-time-parser --now "2026-12-25 21:43:10" "明天下午三点半" "下周三" "3小时后"
2026-12-26T15:30:00+08:00 周六
2026-12-30T09:00:00+08:00 周三（未指定时刻，默认 09:00）
2026-12-26T00:43:10+08:00 周六
```

## 为什么做这个

中文里说时间很少用 ISO 格式：微信群里是「明早九点半」，待办里是「下周三」，提醒里是「3小时后」。`cn-time-parser` 把这些说法变成 `2026-12-26T09:30:00` 这样的确定值，并告诉你这个结果的**精度**（只说了日期，还是精确到分钟）和**是否发生了顺延**。

- 纯 MoonBit，只依赖 `moonbitlang/core`
- 库和 CLI 共用同一套解析器
- 不猜、不吞字：整个输入必须被完整识别，失败时给出中文错误信息和出错位置
- 所有结果都是纯函数 `parse(text, now)`，方便测试和复现

## 支持的说法

| 类别 | 例子 | 解析结果（`now = 2026-12-25 21:43:10`，周五） |
| --- | --- | --- |
| 相对日 | `今天` `明天` `后天` `大后天` `昨天` `前天` | `2026-12-26 09:00:00` |
| 融合时段词 | `今晚` `明晚` `昨晚` `明早` `今早` `今晨` | `今晚` → `2026-12-25 20:00:00`，`明早` → `2026-12-26 08:00:00` |
| 时段词 + 钟点 | `明早9点半` `今晚八点` `明晚8点` | 融合词的时段会作用到后面的钟点上 |
| 星期 | `周三` `星期五` `下周三` `下下周三` `上周三` `这周五` `本周日` `周末` | `下周三` → `2026-12-30 09:00:00` |
| 月日 | `12月25日` `2月29日` `1月1日` | `2月29日` → `2028-02-29 09:00:00`（自动找下一个闰年） |
| 只有月份 | `12月` `11月` | 当月/下一年 11 月 1 日 |
| 只有号数 | `25号` `5号` `31号` | `5号` → `2027-01-05 09:00:00` |
| 完整日期 | `2027年1月5日` `二〇二七年一月五日` `2027-01-05 08:30` `2027/01/05` | `2027-01-05 08:30:00` |
| 只有年份 | `2026年` | `2026-01-01 09:00:00` |
| 钟点 | `9点` `9点30` `9点30分15秒` `15:30` `三点一刻` `三点三刻` `三点零五分` `十五点二十分` | `9点30` → `2026-12-26 09:30:00` |
| 时段 + 钟点 | `上午9点` `下午3点` `晚上八点半` `凌晨2点` `中午1点` `下午15点` | `下午3点` → `2026-12-26 15:00:00` |
| 只有时段 | `半夜` `傍晚` | `半夜` → `2026-12-26 00:00:00`，`傍晚` → `2026-12-26 18:00:00` |
| 时长 | `3小时后` `两天后` `一个半小时后` `半小时后` `30分钟前` `2周后` `3天前` `45秒后` | `一个半小时后` → `2026-12-25 23:13:10` |
| 时长 + 钟点 | `2天后下午3点` `两天后的下午三点半` | `2026-12-27 15:00:00` |

输入层面还做了这些容错：

- 全角数字、全角冒号自动转半角（`２０２６年１２月３１日`、`１５：３０`）
- 多余的空白会被忽略
- 结尾的 `。` `！` `？` `～` 等标点会被去掉
- 中文数字支持 `〇/零/一/二/两/三…`、大写 `壹贰叁`、`十/百/千/万`

## 解析规则

1. **只给日期不给时刻时，默认 `09:00:00`**，`has_time = false`，`precision` 为 `Day` / `Month` / `Year`。
2. **只有时刻、没有日期时**：如果今天这个时刻已经过去，就顺延到明天，并置 `rolled = true`。
   例：21:43 说「下午3点」→ 明天 15:00。
3. **月日 / 号数 / 月份不带年份时**：如果今年这一天已经过去，就取明年的，`rolled = true`；今年还没到就取今年。
4. **星期**：`周三` 取最近的下一个周三（今天是周三就是今天）；`下周三` 是下一个自然周；`上周三` 是上一个自然周；`周末` 指最近的周六。
5. **显式写了年份的日期不会顺延**（写 2027 就是 2027），`explicit_year = true`。
6. **融合时段词**（`今晚` / `明晚` / `昨晚` → 20:00；`明早` / `今早` / `今晨` → 08:00）既给出默认时刻，也会作用到后面的钟点上：`今晚8点` = 20:00，`明早9点半` = 09:30。`今晚12点` 是次日 00:00。
7. **时段词 + 24 小时制钟点**：`下午15点` = 15:00（只做 12 小时制换算，不重复加 12）。
8. **未带时段的钟点按字面理解**：`明天三点` = 03:00。想要下午请写 `明天下午三点`。
9. **时长**以 `now` 为锚点直接加减（`has_date = false`、`has_time = false`）；时长后面可以接「的」和一个钟点，如 `2天后下午3点`。
10. **严格匹配整个输入**：没识别完的尾巴会报 `UnexpectedInput`，不会悄悄忽略（`30分钟后见` 会提示第 6 个字符起「见」无法识别）。

### 精度 `Precision`

| 值 | 含义 | 例子 |
| --- | --- | --- |
| `Year` | 只说到年 | `2026年` |
| `Month` | 只说到月 | `2027年3月` |
| `Day` | 说到日期 / 星期 / 号数 | `明天` `下周三` `25号` |
| `Period` | 只说到时段 | `今晚` `半夜` `傍晚` |
| `Hour` | 精确到小时 | `下午3点` `3小时后` |
| `Minute` | 精确到分钟 | `9点30` `明天下午三点半` |
| `Second` | 精确到秒 | `9点30分15秒` `45秒后` |

## 安装与构建

需要 MoonBit 工具链（本项目在 `moon 0.1.20261218` 上开发）。

```sh
moon check --deny-warn      # 类型检查，零警告
moon test --target all      # 全部测试（wasm-gc / js / native）
moon test --target all --release
moon build --release        # 构建
```

## 作为库使用

在 `moon.mod` 里添加依赖后，在 `moon.pkg` 中导入（别名按需自取）：

```moonbit
import {
  "bailebao0-source/cn-time-parser" @t,
}
```

```moonbit
let now = @t.DateTime::{
  year: 2026,
  month: 12,
  day: 25,
  hour: 21,
  minute: 43,
  second: 10,
}

match @t.parse("明天下午三点半", now) {
  Ok(r) => {
    println(r.datetime.format_iso()) // 2026-12-26T15:30:00
    println(r.datetime.weekday_cn()) // 周六
    println(r.precision.name()) // minute
    println(r.has_date) // true
    println(r.has_time) // true
  }
  Err(e) => println(e.message())
}
```

`parse(text, now)` 只接受一个朴素日历时间 `DateTime`（无时区），不读系统时钟，也不做时区换算，所以结果在任何机器上都可复现。需要 Unix 时间戳时再显式给出偏移：

```moonbit
r.datetime.to_unix_seconds(480) // 按 UTC+8 换算成 Unix 秒
@t.DateTime::from_unix_ms(1798270200000L, 480) // 2026-12-26 15:30:00（UTC+8）
```

### 返回类型

```moonbit
pub(all) struct Resolved {
  datetime : DateTime       // 解析出的日期时间
  precision : Precision     // 输入实际说到的精度
  has_date : Bool           // 输入里是否明确给出了日期（相对日、星期、月日等都算）
  has_time : Bool           // 输入里是否给出了时刻（含时段词给出的默认时刻）
  explicit_year : Bool      // 是否显式写了年份
  rolled : Bool             // 是否因为“已过去”而顺延
}
```

### 错误类型

`ParseError` 是 `pub(all) suberror`，可以直接模式匹配，也可以调 `.message()` 拿中文说明：

| 构造器 | 触发例子 | `message()` |
| --- | --- | --- |
| `EmptyInput` | `""`、`"   "` | `输入为空` |
| `InvalidMonth(Int32)` | `13月5日` | `月份超出范围：13` |
| `InvalidDate(Int32, Int32, Int32)` | `2月30日`、`2027年2月29日` | `不是有效的日期：2026-2-30` |
| `InvalidTime(String)` | `25:00`、`4点60分`、`24点` | `不是有效的时刻：25:00:00` |
| `UnexpectedInput(Int32, String)` | `胡说`、`明天见` | `第3个字符起无法识别：「见」` |

`UnexpectedInput` 的位置从 1 开始数，片段最多附带 12 个字符。

### 其他公开函数

- `is_leap_year(year)`、`days_in_month(year, month)`、`is_valid_date(year, month, day)`
- `DateTime::add_days(n)`、`DateTime::add_seconds(n)`、`DateTime::weekday()`（1 = 周一 … 7 = 周日）、`DateTime::weekday_cn()`、`DateTime::format()`、`DateTime::format_iso()`、`DateTime::compare_to(other)`、`DateTime::is_before(other)`、`DateTime::is_at_or_after(other)`、`DateTime::to_unix_seconds(offset_minutes)`、`DateTime::from_unix_ms(ms, offset_minutes)`
- `parse_chinese_int("两千零二十六")` → `Some(2026)`、`parse_chinese_digits("二〇二六")` → `Some(2026)`

## 命令行工具

```sh
moon run cmd/main -- "明天下午三点半"
moon run cmd/main -- --now "2026-12-25 21:43:10" "下周三" "12月25日晚上8点"
moon run cmd/main -- --json "3小时后"
```

选项：

- `--now <时间>`：参考时间，格式 `YYYY-MM-DD HH:MM[:SS]`（按 UTC+8 理解）；省略时用当前时间
- `--json`：每行输出一个 JSON 对象
- `-h` / `--help`、`-V` / `--version`

普通输出在 UTC+8 下给出带偏移的 ISO 时间、星期，并在需要时附注「未指定时刻，默认 09:00」或「已顺延」：

```text
$ moon run cmd/main -- --now "2026-12-25 21:43:10" "明晚8点" "2月29日" "30分钟后见"
2026-12-26T20:00:00+08:00 周六
2028-02-29T09:00:00+08:00 周二（已顺延）（未指定时刻，默认 09:00）
✗ 30分钟后见：第6个字符起无法识别：「见」
```

`--json` 输出示例：

```json
{"input":"3小时后","ok":true,"datetime":"2026-12-26T00:43:10+08:00","date":"2026-12-26","time":"00:43:10","weekday":"周六","unix_seconds":1798216990,"precision":"hour","has_date":false,"has_time":false,"explicit_year":false,"rolled":false}
{"input":"30分钟后见","ok":false,"error":"第6个字符起无法识别：「见」"}
```

解析失败时进程退出码为 1（有多个短语时，其余短语照常解析）。

## 已知限制

- 只支持公历，不做农历、节气、节假日
- 不支持周期/重复表达（`每周一`、`每天早上`）
- 不支持 `下个月3号`、`月底`、`年初` 这类表达
- 不支持时区词（`北京时间`）和星期缩写
- 不支持一句多个时间点（`明天下午3点到5点` 只接受第一个时间的语法会被判为多余内容）
- 未带时段的钟点按字面 24 小时制理解（见规则 8）
- 中文数字上限为 `万` 级别，不处理 `亿`

这些都可以在后续版本里补，欢迎提 issue。

## 项目结构

```text
cn-time-parser/
├── moon.mod              # 模块元数据（bailebao0-source/cn-time-parser）
├── moon.pkg              # 根包，库
├── datetime.mbt          # 日历运算、星期、格式化、Unix 换算
├── numeral.mbt           # 中文数字解析
├── parser.mbt            # 短语解析器与 parse()
├── *_wbtest.mbt          # 白盒测试（datetime / numeral / parser）
├── cmd/main/             # 命令行工具
└── .github/workflows/    # CI：check --deny-warn、fmt diff、多后端测试
```

## License

Apache-2.0
