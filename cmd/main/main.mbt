///|
let version : String = "0.1.0"

///|
let help_text : String =
  #|cn-time-parser —— 把中文时间短语解析成确切的日期时间
  #|
  #|用法:
  #|  cn-time-parser [选项] <短语> [<短语> ...]
  #|
  #|选项:
  #|  --now <时间>   参考时间，格式 "YYYY-MM-DD HH:MM[:SS]"（按 UTC+8 理解）
  #|                 省略时使用当前时间（UTC+8）
  #|  --json         每行输出一个 JSON 对象
  #|  -h, --help     显示本帮助
  #|  -V, --version  显示版本号
  #|
  #|示例:
  #|  cn-time-parser "明天下午三点半"
  #|  cn-time-parser --now "2026-12-25 21:43:10" "下周三" "12月25日晚上8点"
  #|  cn-time-parser --json "3小时后"
  #|
  #|说明:
  #|  只给日期不说时刻时默认 09:00:00；只有时刻且已经过去时顺延到次日。
  #|  支持: 今天/明天/后天/大后天/昨天/前天/今晚/明晚/明早、
  #|        周X/下周X/下下周X/本周X、M月D日、YYYY年M月D日、D号、
  #|        中文数字（三点半、二十五日）、时段词（上午/下午/中午/晚上/凌晨...）、
  #|        N小时后/N天后/N分钟前 等。

///|
fn print_help() -> Unit {
  println(help_text)
}

///|
/// Split `s` on any of ` `, `\t` or `T`.
fn split_fields(s : String) -> Array[String] {
  let out : Array[String] = []
  let chars = s.to_array()
  let mut start = 0
  let mut i = 0
  while i <= chars.length() {
    let sep = i == chars.length() ||
      chars[i] == ' ' ||
      chars[i] == '\t' ||
      chars[i] == 'T'
    if sep {
      if i > start {
        out.push(String::from_array(chars[start:i]))
      }
      start = i + 1
    }
    i = i + 1
  }
  out
}

///|
fn split_on(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let chars = s.to_array()
  let mut start = 0
  let mut i = 0
  while i <= chars.length() {
    if i == chars.length() || chars[i] == sep {
      out.push(String::from_array(chars[start:i]))
      start = i + 1
    }
    i = i + 1
  }
  out
}

///|
fn parse_uint(s : String) -> Int32? {
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut v = 0
  for c in chars {
    if c < '0' || c > '9' {
      return None
    }
    v = v * 10 + (c.to_int() - 48)
  }
  Some(v)
}

///|
/// Parse `"YYYY-MM-DD[ HH:MM[:SS]]"` (a `T` separator is also accepted).
fn parse_now_arg(text : String) -> @t.DateTime? {
  let fields = split_fields(text.trim().to_owned())
  let date_fields = match fields {
    [d] => split_on(d, '-')
    [d, _] => split_on(d, '-')
    _ => return None
  }
  let (y, m, d) = match date_fields {
    [a, b, c] =>
      match (parse_uint(a), parse_uint(b), parse_uint(c)) {
        (Some(y), Some(m), Some(d)) => (y, m, d)
        _ => return None
      }
    _ => return None
  }
  if !@t.is_valid_date(y, m, d) {
    return None
  }
  let mut hour = 0
  let mut minute = 0
  let mut second = 0
  match fields {
    [_] => ()
    [_, t] => {
      let tf = split_on(t, ':')
      match tf {
        [h, mi] =>
          match (parse_uint(h), parse_uint(mi)) {
            (Some(hh), Some(mm)) => {
              hour = hh
              minute = mm
            }
            _ => return None
          }
        [h, mi, se] =>
          match (parse_uint(h), parse_uint(mi), parse_uint(se)) {
            (Some(hh), Some(mm), Some(ss)) => {
              hour = hh
              minute = mm
              second = ss
            }
            _ => return None
          }
        _ => return None
      }
    }
    _ => return None
  }
  if hour > 23 || minute > 59 || second > 59 {
    return None
  }
  Some(@t.DateTime::{ year: y, month: m, day: d, hour, minute, second, })
}

///|
fn json_ok(phrase : String, r : @t.Resolved) -> String {
  let dt = r.datetime
  let iso = dt.format_iso()
  let secs = dt.to_unix_seconds(480)
  let obj : Map[String, @json.Json] = {
    "input": @json.Json::string(phrase),
    "ok": @json.Json::boolean(true),
    "datetime": @json.Json::string(iso + "+08:00"),
    "date": @json.Json::string(iso[:10].to_owned()),
    "time": @json.Json::string(iso[11:].to_owned()),
    "weekday": @json.Json::string(dt.weekday_cn()),
    "unix_seconds": @json.Json::number(0.0, repr=secs.to_string()),
    "precision": @json.Json::string(r.precision.name()),
    "has_date": @json.Json::boolean(r.has_date),
    "has_time": @json.Json::boolean(r.has_time),
    "explicit_year": @json.Json::boolean(r.explicit_year),
    "rolled": @json.Json::boolean(r.rolled),
  }
  @json.Json::object(obj).stringify()
}

///|
fn json_err(phrase : String, message : String) -> String {
  let obj : Map[String, @json.Json] = {
    "input": @json.Json::string(phrase),
    "ok": @json.Json::boolean(false),
    "error": @json.Json::string(message),
  }
  @json.Json::object(obj).stringify()
}

///|
fn plain_text(r : @t.Resolved) -> String {
  let dt = r.datetime
  let mut s = dt.format_iso() + "+08:00 " + dt.weekday_cn()
  if r.rolled {
    s = s + "（已顺延）"
  }
  if r.has_date && !r.has_time {
    s = s + "（未指定时刻，默认 09:00）"
  }
  s
}

///|
fn main {
  let args = @env.args()
  let mut json = false
  let mut now : @t.DateTime? = None
  let phrases : Array[String] = []
  let mut problem : String? = None
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    if a == "--json" {
      json = true
      i = i + 1
    } else if a == "--now" {
      if i + 1 >= args.length() {
        problem = Some("--now 后面缺少时间参数")
        i = args.length() + 1
      } else {
        match parse_now_arg(args[i + 1]) {
          Some(dt) => {
            now = Some(dt)
            i = i + 2
          }
          None => {
            problem = Some("无法解析 --now 的值：" + args[i + 1])
            i = args.length() + 1
          }
        }
      }
    } else if a == "-h" || a == "--help" {
      print_help()
      return
    } else if a == "-V" || a == "--version" {
      println("cn-time-parser " + version)
      return
    } else if a.length() > 0 && a.to_array()[0] == '-' {
      problem = Some("未知选项：" + a)
      i = args.length() + 1
    } else {
      phrases.push(a)
      i = i + 1
    }
  }
  match problem {
    Some(msg) => {
      println("错误：" + msg)
      println("用 --help 查看用法。")
      @env.exit(2)
    }
    None => ()
  }
  if phrases.length() == 0 {
    print_help()
    @env.exit(2)
  }
  let reference = match now {
    Some(dt) => dt
    None => @t.DateTime::from_unix_ms(@env.now().reinterpret_as_int64(), 480)
  }
  let mut failed = false
  for phrase in phrases {
    match @t.parse(phrase, reference) {
      Ok(r) => println(if json { json_ok(phrase, r) } else { plain_text(r) })
      Err(e) => {
        failed = true
        let msg = e.message()
        println(
          if json {
            json_err(phrase, msg)
          } else {
            "✗ " + phrase + "：" + msg
          },
        )
      }
    }
  }
  if failed {
    @env.exit(1)
  }
}
