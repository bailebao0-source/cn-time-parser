///|
/// Granularity that was actually stated in the input text, from coarsest to
/// finest. A date without a clock time yields `Day` (and a default 09:00
/// time); a period word alone such as `下午` yields `Period`.
#derive(Eq, Debug)
pub(all) enum Precision {
  Year
  Month
  Day
  Period
  Hour
  Minute
  Second
}

///|
/// Lower-case English name of a precision: `year`, `month`, `day`, `period`,
/// `hour`, `minute` or `second`.
pub fn Precision::name(self : Precision) -> String {
  match self {
    Year => "year"
    Month => "month"
    Day => "day"
    Period => "period"
    Hour => "hour"
    Minute => "minute"
    Second => "second"
  }
}

///|
/// Result of resolving a Chinese time expression against a reference `now`.
#derive(Eq, Debug)
pub(all) struct Resolved {
  datetime : DateTime
  precision : Precision
  /// The text contained date information (absolute date, relative day or weekday).
  has_date : Bool
  /// The text contained time-of-day information (clock time or a period word).
  has_time : Bool
  /// The year was written out explicitly (or implied by `今年/明年/去年`).
  explicit_year : Bool
  /// The result was pushed forward because the implied moment had already passed
  /// or because the implied year/month/weekday had already gone by.
  rolled : Bool
}

///|
pub(all) suberror ParseError {
  EmptyInput
  InvalidMonth(Int32)
  InvalidDate(Int32, Int32, Int32)
  InvalidTime(String)
  UnexpectedInput(Int32, String)
}

///|
/// Human-readable (Chinese) explanation of a parse error.
pub fn ParseError::message(self : ParseError) -> String {
  match self {
    EmptyInput => "输入为空"
    InvalidMonth(m) => "月份超出范围：" + m.to_string()
    InvalidDate(y, m, d) =>
      "不是有效的日期：" +
      y.to_string() +
      "-" +
      m.to_string() +
      "-" +
      d.to_string()
    InvalidTime(text) => "不是有效的时刻：" + text
    UnexpectedInput(pos, rest) =>
      "第" +
      (pos + 1).to_string() +
      "个字符起无法识别：「" +
      rest +
      "」"
  }
}

///|
priv struct Cursor {
  chars : Array[Char]
  mut pos : Int32
}

///|
fn Cursor::new(chars : Array[Char]) -> Cursor {
  Cursor::{ chars, pos: 0, }
}

///|
fn Cursor::eof(self : Cursor) -> Bool {
  self.pos >= self.chars.length()
}

///|
fn Cursor::peek(self : Cursor) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn Cursor::starts_with(self : Cursor, s : String) -> Bool {
  let target = s.to_array()
  let n = target.length()
  if self.pos + n > self.chars.length() {
    return false
  }
  let mut i = 0
  let mut ok = true
  while i < n && ok {
    if self.chars[self.pos + i] != target[i] {
      ok = false
    }
    i = i + 1
  }
  ok
}

///|
/// Consume `s` if it appears at the cursor; returns whether it was consumed.
fn Cursor::eat(self : Cursor, s : String) -> Bool {
  if self.starts_with(s) {
    self.pos = self.pos + s.char_length()
    true
  } else {
    false
  }
}

///|
fn Cursor::skip_spaces(self : Cursor) -> Unit {
  let mut go = true
  while go {
    match self.peek() {
      Some(c) =>
        if c == ' ' || c == '\t' || c == '\n' || c == '\r' {
          self.pos = self.pos + 1
        } else {
          go = false
        }
      None => go = false
    }
  }
}

///|
/// Read up to `max_digits` ASCII digits; returns `(value, count)`.
fn Cursor::read_ascii_digits(
  self : Cursor,
  max_digits : Int32,
) -> (Int32, Int32) {
  let mut value = 0
  let mut count = 0
  let mut go = true
  while go && count < max_digits {
    match self.peek() {
      Some(c) =>
        if c >= '0' && c <= '9' {
          value = value * 10 + (c.to_int() - 48)
          self.pos = self.pos + 1
          count = count + 1
        } else {
          go = false
        }
      None => go = false
    }
  }
  (value, count)
}

///|
/// Read a number written either in ASCII digits (`25`) or in Chinese numerals
/// (`二十五`). Restores the cursor and returns `None` when no number is present.
fn Cursor::read_number(self : Cursor) -> Int32? {
  match self.peek() {
    None => None
    Some(c) =>
      if c >= '0' && c <= '9' {
        let (v, n) = self.read_ascii_digits(9)
        if n > 0 {
          Some(v)
        } else {
          None
        }
      } else if is_cn_numeral_char(c) {
        let start = self.pos
        let mut go = true
        while go {
          match self.peek() {
            Some(ch) =>
              if is_cn_numeral_char(ch) {
                self.pos = self.pos + 1
              } else {
                go = false
              }
            None => go = false
          }
        }
        let token = String::from_array(self.chars[start:self.pos])
        match parse_chinese_int(token) {
          Some(v) => Some(v)
          None => {
            self.pos = start
            None
          }
        }
      } else {
        None
      }
  }
}

///|
/// Read a four-character year: `2026` or `二〇二六`. Restores the cursor on
/// failure.
fn Cursor::read_year(self : Cursor) -> Int32? {
  let save = self.pos
  let (v, n) = self.read_ascii_digits(4)
  let mut more_digit = false
  match self.peek() {
    Some(c) => if c >= '0' && c <= '9' { more_digit = true }
    None => ()
  }
  if n == 4 && !more_digit {
    return Some(v)
  }
  self.pos = save
  let mut v2 = 0
  let mut n2 = 0
  let mut go = true
  while go && n2 < 4 {
    match self.peek() {
      Some(c) =>
        match cn_digit_value(c) {
          Some(d) => {
            v2 = v2 * 10 + d
            self.pos = self.pos + 1
            n2 = n2 + 1
          }
          None => go = false
        }
      None => go = false
    }
  }
  if n2 == 4 {
    Some(v2)
  } else {
    self.pos = save
    None
  }
}

///|
/// Replace full-width digits and punctuation with their ASCII counterparts and
/// turn ideographic spaces into plain spaces, so the parser only deals with
/// ASCII separators afterwards.
fn normalize(text : String) -> Array[Char] {
  let out : Array[Char] = []
  for c in text.to_array() {
    let code = c.to_int()
    if code >= 0xFF10 && code <= 0xFF19 {
      out.push((code - 0xFEE0).unsafe_to_char())
    } else if code == 0xFF1A {
      out.push(':')
    } else if code == 0xFF0D {
      out.push('-')
    } else if code == 0xFF0F {
      out.push('/')
    } else if code == 0xFF0E {
      out.push('.')
    } else if code == 0x3000 {
      out.push(' ')
    } else {
      out.push(c)
    }
  }
  out
}

///|
priv struct DatePart {
  date : DateTime
  precision : Precision
  explicit_year : Bool
  rolled : Bool
  period : Period?
}

///|
priv struct Clock {
  hour : Int32
  minute : Int32
  second : Int32
  precision : Precision
  carry_day : Bool
}

///|
priv struct MonthDay {
  month : Int32
  day : Int32
  has_day : Bool
}

///|
fn date_at_midnight(y : Int32, m : Int32, d : Int32) -> DateTime {
  DateTime::{ year: y, month: m, day: d, hour: 0, minute: 0, second: 0, }
}

///|
/// `YYYY-M-D`, `YYYY/M/D` or `YYYY.M.D` (1-2 digit month and day).
fn try_iso_date(cur : Cursor) -> Result[DatePart?, ParseError] {
  let start = cur.pos
  let (yv, yn) = cur.read_ascii_digits(4)
  if yn != 4 {
    cur.pos = start
    return Ok(None)
  }
  let mut sep = '-'
  let mut has_sep = false
  match cur.peek() {
    Some(c) =>
      if c == '-' || c == '/' || c == '.' {
        sep = c
        has_sep = true
      }
    None => ()
  }
  if !has_sep {
    cur.pos = start
    return Ok(None)
  }
  cur.pos = cur.pos + 1
  let (mv, mn) = cur.read_ascii_digits(2)
  let mut second_sep = false
  match cur.peek() {
    Some(c) => if c == sep { second_sep = true }
    None => ()
  }
  if mn < 1 || mn > 2 || !second_sep {
    cur.pos = start
    return Ok(None)
  }
  cur.pos = cur.pos + 1
  let (dv, dn) = cur.read_ascii_digits(2)
  if dn < 1 || dn > 2 {
    cur.pos = start
    return Ok(None)
  }
  if mv < 1 || mv > 12 {
    return Err(ParseError::InvalidMonth(mv))
  }
  if !is_valid_date(yv, mv, dv) {
    return Err(ParseError::InvalidDate(yv, mv, dv))
  }
  Ok(
    Some(DatePart::{
      date: date_at_midnight(yv, mv, dv),
      precision: Precision::Day,
      explicit_year: true,
      rolled: false,
      period: None,
    }),
  )
}

///|
/// `M月` with an optional `D日` / `D号`. Restores the cursor when there is no
/// `月`.
fn read_month_day(cur : Cursor) -> Result[MonthDay?, ParseError] {
  let start = cur.pos
  match cur.read_number() {
    None => Ok(None)
    Some(m) => {
      if !cur.eat("月") {
        cur.pos = start
        return Ok(None)
      }
      if m < 1 || m > 12 {
        return Err(ParseError::InvalidMonth(m))
      }
      let day_start = cur.pos
      let mut result = MonthDay::{ month: m, day: 1, has_day: false, }
      match cur.read_number() {
        Some(d) =>
          if cur.eat("日") || cur.eat("号") {
            result = MonthDay::{ month: m, day: d, has_day: true, }
          } else {
            cur.pos = day_start
          }
        None => ()
      }
      Ok(Some(result))
    }
  }
}

///|
fn day_after_month(month : Int32, now : DateTime) -> DatePart {
  let mut y = now.year
  let mut rolled = false
  if month < now.month {
    y = y + 1
    rolled = true
  }
  DatePart::{
    date: date_at_midnight(y, month, 1),
    precision: Precision::Month,
    explicit_year: false,
    rolled,
    period: None,
  }
}

///|
/// `M月D日` without a year: pick the earliest year `>= now.year` in which the
/// date is valid and not before today.
fn try_month_day_without_year(
  cur : Cursor,
  now : DateTime,
) -> Result[DatePart?, ParseError] {
  match read_month_day(cur) {
    Err(e) => Err(e)
    Ok(None) => Ok(None)
    Ok(Some(md)) =>
      if !md.has_day {
        Ok(Some(day_after_month(md.month, now)))
      } else if md.day < 1 || md.day > 31 {
        Err(ParseError::InvalidDate(now.year, md.month, md.day))
      } else {
        let today = date_at_midnight(now.year, now.month, now.day)
        let mut y = now.year
        let mut found : Int32? = None
        let mut tries = 0
        while tries <= 8 && found == None {
          if is_valid_date(y, md.month, md.day) &&
            date_at_midnight(y, md.month, md.day).is_at_or_after(today) {
            found = Some(y)
          }
          y = y + 1
          tries = tries + 1
        }
        match found {
          Some(fy) =>
            Ok(
              Some(DatePart::{
                date: date_at_midnight(fy, md.month, md.day),
                precision: Precision::Day,
                explicit_year: false,
                rolled: fy != now.year,
                period: None,
              }),
            )
          None => Err(ParseError::InvalidDate(now.year, md.month, md.day))
        }
      }
  }
}

///|
/// `今年/明年/去年` optionally followed by `M月D日`.
fn try_year_word_date(
  cur : Cursor,
  now : DateTime,
) -> Result[DatePart?, ParseError] {
  let mut year = now.year
  let mut matched = true
  if cur.eat("今年") || cur.eat("本年") {
    year = now.year
  } else if cur.eat("明年") {
    year = now.year + 1
  } else if cur.eat("去年") || cur.eat("上年") {
    year = now.year - 1
  } else {
    matched = false
  }
  if !matched {
    return Ok(None)
  }
  match read_month_day(cur) {
    Err(e) => Err(e)
    Ok(None) =>
      if year < 1 || year > 9999 {
        Err(ParseError::InvalidDate(year, 1, 1))
      } else {
        Ok(
          Some(DatePart::{
            date: date_at_midnight(year, 1, 1),
            precision: Precision::Year,
            explicit_year: true,
            rolled: false,
            period: None,
          }),
        )
      }
    Ok(Some(md)) =>
      if year < 1 || year > 9999 || !is_valid_date(year, md.month, md.day) {
        Err(ParseError::InvalidDate(year, md.month, md.day))
      } else {
        Ok(
          Some(DatePart::{
            date: date_at_midnight(year, md.month, md.day),
            precision: if md.has_day {
              Precision::Day
            } else {
              Precision::Month
            },
            explicit_year: true,
            rolled: false,
            period: None,
          }),
        )
      }
  }
}

///|
/// `YYYY年M月D日`, `YYYY年M月`, `YYYY年` (the year may use Chinese digits, e.g.
/// `二〇二六年十二月二十五日`).
fn try_cn_year_date(cur : Cursor) -> Result[DatePart?, ParseError] {
  let start = cur.pos
  match cur.read_year() {
    None => Ok(None)
    Some(year) => {
      if !cur.eat("年") {
        cur.pos = start
        return Ok(None)
      }
      let mut dp = DatePart::{
        date: date_at_midnight(year, 1, 1),
        precision: Precision::Year,
        explicit_year: true,
        rolled: false,
        period: None,
      }
      match read_month_day(cur) {
        Err(e) => return Err(e)
        Ok(None) => ()
        Ok(Some(md)) =>
          if !is_valid_date(year, md.month, md.day) {
            return Err(ParseError::InvalidDate(year, md.month, md.day))
          } else {
            dp = DatePart::{
              date: date_at_midnight(year, md.month, md.day),
              precision: if md.has_day {
                Precision::Day
              } else {
                Precision::Month
              },
              explicit_year: true,
              rolled: false,
              period: None,
            }
          }
      }
      // `2026` alone is only a year when it is in a sensible range.
      if year < 1900 || year > 2200 {
        return Err(ParseError::InvalidDate(year, 1, 1))
      }
      Ok(Some(dp))
    }
  }
}

///|
/// A bare day of month: `25号`, `25日`.
fn try_day_number(
  cur : Cursor,
  now : DateTime,
) -> Result[DatePart?, ParseError] {
  let start = cur.pos
  match cur.read_number() {
    None => Ok(None)
    Some(d) => {
      if !(cur.eat("号") || cur.eat("日")) {
        cur.pos = start
        return Ok(None)
      }
      if d < 1 || d > 31 {
        return Err(ParseError::InvalidDate(now.year, now.month, d))
      }
      if is_valid_date(now.year, now.month, d) && d >= now.day {
        Ok(
          Some(DatePart::{
            date: date_at_midnight(now.year, now.month, d),
            precision: Precision::Day,
            explicit_year: false,
            rolled: false,
            period: None,
          }),
        )
      } else {
        let mut ny = now.year
        let mut nm = now.month + 1
        if nm > 12 {
          nm = 1
          ny = ny + 1
        }
        if is_valid_date(ny, nm, d) {
          Ok(
            Some(DatePart::{
              date: date_at_midnight(ny, nm, d),
              precision: Precision::Day,
              explicit_year: false,
              rolled: true,
              period: None,
            }),
          )
        } else {
          Err(ParseError::InvalidDate(now.year, now.month, d))
        }
      }
    }
  }
}

///|
/// `[这|本|下|下下|上]周X` / `星期X` / `礼拜X`, `周末`, and `下周` alone.
fn try_weekday(cur : Cursor, now : DateTime) -> Result[DatePart?, ParseError] {
  let start = cur.pos
  let mut offset : Int32? = None
  if cur.eat("下下") {
    offset = Some(2)
  } else if cur.eat("下") {
    offset = Some(1)
  } else if cur.eat("上") {
    offset = Some(-1)
  } else if cur.eat("这") || cur.eat("本") {
    offset = Some(0)
  }
  if !(cur.eat("星期") || cur.eat("礼拜") || cur.eat("周")) {
    cur.pos = start
    return Ok(None)
  }
  let mut target : Int32? = None
  if cur.eat("末") {
    target = Some(6)
  } else {
    let mut wd : Int32? = None
    match cur.peek() {
      Some(c) =>
        match c {
          '一' => {
            wd = Some(1)
            cur.pos = cur.pos + 1
          }
          '二' => {
            wd = Some(2)
            cur.pos = cur.pos + 1
          }
          '三' => {
            wd = Some(3)
            cur.pos = cur.pos + 1
          }
          '四' => {
            wd = Some(4)
            cur.pos = cur.pos + 1
          }
          '五' => {
            wd = Some(5)
            cur.pos = cur.pos + 1
          }
          '六' => {
            wd = Some(6)
            cur.pos = cur.pos + 1
          }
          '日' | '天' => {
            wd = Some(7)
            cur.pos = cur.pos + 1
          }
          _ => ()
        }
      None => ()
    }
    target = wd
  }
  if offset == None && target == None {
    cur.pos = start
    return Ok(None)
  }
  let today_days = civil_days(now.year, now.month, now.day)
  let today_wd = iso_weekday_of_days(today_days)
  let monday = today_days - (today_wd - 1)
  let days : Int32 = match (offset, target) {
    (Some(off), Some(tw)) => monday + off * 7 + (tw - 1)
    (Some(off), None) => monday + off * 7
    (None, Some(tw)) => {
      let d0 = monday + (tw - 1)
      if d0 < today_days {
        d0 + 7
      } else {
        d0
      }
    }
    (None, None) => today_days
  }
  let rolled = match offset {
    None => days >= today_days + 7
    Some(_) => false
  }
  let (y, m, d) = civil_from_days(days)
  if y < 1 || y > 9999 {
    return Err(ParseError::InvalidDate(y, m, d))
  }
  Ok(
    Some(DatePart::{
      date: date_at_midnight(y, m, d),
      precision: Precision::Day,
      explicit_year: false,
      rolled,
      period: None,
    }),
  )
}

///|
/// `今天/明天/后天/昨天/前天/大后天/大前天/今晚/明晚/明早/今早/...`
fn try_relative_day(
  cur : Cursor,
  now : DateTime,
) -> Result[DatePart?, ParseError] {
  let mut delta = 0
  let mut matched = true
  let mut fused_period : Period? = None
  if cur.eat("大后天") {
    delta = 3
  } else if cur.eat("大前天") {
    delta = -3
  } else if cur.eat("明晚") {
    delta = 1
    fused_period = Some(Period::{
      kind: 4,
      default_hour: 20,
      default_minute: 0,
    })
  } else if cur.eat("今晚") {
    delta = 0
    fused_period = Some(Period::{
      kind: 4,
      default_hour: 20,
      default_minute: 0,
    })
  } else if cur.eat("昨晚") {
    delta = -1
    fused_period = Some(Period::{
      kind: 4,
      default_hour: 20,
      default_minute: 0,
    })
  } else if cur.eat("明早") || cur.eat("明晨") {
    delta = 1
    fused_period = Some(Period::{ kind: 1, default_hour: 8, default_minute: 0, })
  } else if cur.eat("今早") || cur.eat("今晨") {
    delta = 0
    fused_period = Some(Period::{ kind: 1, default_hour: 8, default_minute: 0, })
  } else if cur.eat("明天") || cur.eat("明日") {
    delta = 1
  } else if cur.eat("后天") {
    delta = 2
  } else if cur.eat("前天") {
    delta = -2
  } else if cur.eat("今天") || cur.eat("今日") {
    delta = 0
  } else if cur.eat("昨天") || cur.eat("昨日") {
    delta = -1
  } else {
    matched = false
  }
  if !matched {
    return Ok(None)
  }
  let target = now.add_days(delta)
  if target.year < 1 || target.year > 9999 {
    return Err(ParseError::InvalidDate(target.year, target.month, target.day))
  }
  Ok(
    Some(DatePart::{
      date: date_at_midnight(target.year, target.month, target.day),
      precision: Precision::Day,
      explicit_year: false,
      rolled: false,
      period: fused_period,
    }),
  )
}

///|
fn try_parse_date(
  cur : Cursor,
  now : DateTime,
) -> Result[DatePart?, ParseError] {
  cur.skip_spaces()
  match try_relative_day(cur, now) {
    Err(e) => return Err(e)
    Ok(Some(dp)) => return Ok(Some(dp))
    Ok(None) => ()
  }
  match try_weekday(cur, now) {
    Err(e) => return Err(e)
    Ok(Some(dp)) => return Ok(Some(dp))
    Ok(None) => ()
  }
  match try_iso_date(cur) {
    Err(e) => return Err(e)
    Ok(Some(dp)) => return Ok(Some(dp))
    Ok(None) => ()
  }
  match try_year_word_date(cur, now) {
    Err(e) => return Err(e)
    Ok(Some(dp)) => return Ok(Some(dp))
    Ok(None) => ()
  }
  match try_cn_year_date(cur) {
    Err(e) => return Err(e)
    Ok(Some(dp)) => return Ok(Some(dp))
    Ok(None) => ()
  }
  match try_month_day_without_year(cur, now) {
    Err(e) => return Err(e)
    Ok(Some(dp)) => return Ok(Some(dp))
    Ok(None) => ()
  }
  match try_day_number(cur, now) {
    Err(e) => return Err(e)
    Ok(Some(dp)) => return Ok(Some(dp))
    Ok(None) => ()
  }
  Ok(None)
}

///|
priv struct Period {
  kind : Int32
  default_hour : Int32
  default_minute : Int32
}

///|
fn match_period(cur : Cursor) -> Period? {
  if cur.eat("凌晨") {
    Some(Period::{ kind: 0, default_hour: 0, default_minute: 0, })
  } else if cur.eat("清晨") {
    Some(Period::{ kind: 1, default_hour: 6, default_minute: 0, })
  } else if cur.eat("早晨") {
    Some(Period::{ kind: 1, default_hour: 7, default_minute: 0, })
  } else if cur.eat("早上") {
    Some(Period::{ kind: 1, default_hour: 8, default_minute: 0, })
  } else if cur.eat("上午") {
    Some(Period::{ kind: 1, default_hour: 9, default_minute: 0, })
  } else if cur.eat("中午") {
    Some(Period::{ kind: 2, default_hour: 12, default_minute: 0, })
  } else if cur.eat("下午") {
    Some(Period::{ kind: 3, default_hour: 14, default_minute: 0, })
  } else if cur.eat("傍晚") {
    Some(Period::{ kind: 3, default_hour: 18, default_minute: 0, })
  } else if cur.eat("晚上") {
    Some(Period::{ kind: 4, default_hour: 20, default_minute: 0, })
  } else if cur.eat("夜里") {
    Some(Period::{ kind: 4, default_hour: 22, default_minute: 0, })
  } else if cur.eat("夜晚") {
    Some(Period::{ kind: 4, default_hour: 22, default_minute: 0, })
  } else if cur.eat("半夜") {
    Some(Period::{ kind: 5, default_hour: 0, default_minute: 0, })
  } else if cur.eat("午夜") {
    Some(Period::{ kind: 5, default_hour: 0, default_minute: 0, })
  } else {
    None
  }
}

///|
fn clock_error(h : Int32, m : Int32, s : Int32) -> ParseError {
  ParseError::InvalidTime(h.to_string() + ":" + pad2(m) + ":" + pad2(s))
}

///|
/// Parse a clock time: `15:30`, `15:30:05`, `3点`, `三点半`, `3点20分`,
/// `3点1刻`, `3点20分5秒`, `3点整`, `3时30分`.
/// Returns `Ok(None)` (cursor restored) when the text does not start a clock.
fn parse_clock(cur : Cursor) -> Result[Clock?, ParseError] {
  let start = cur.pos
  // colon form
  let (h, hn) = cur.read_ascii_digits(2)
  let mut has_colon = false
  match cur.peek() {
    Some(c) => if c == ':' { has_colon = true }
    None => ()
  }
  if hn >= 1 && has_colon {
    cur.pos = cur.pos + 1
    let (m, mn) = cur.read_ascii_digits(2)
    if mn < 1 {
      return Err(clock_error(h, -1, 0))
    }
    let mut s = 0
    let mut has_sec = false
    let mut second_colon = false
    match cur.peek() {
      Some(c) => if c == ':' { second_colon = true }
      None => ()
    }
    if second_colon {
      cur.pos = cur.pos + 1
      let (sv, sn) = cur.read_ascii_digits(2)
      if sn < 1 {
        return Err(clock_error(h, m, -1))
      }
      s = sv
      has_sec = true
    }
    if h > 23 || m > 59 || s > 59 {
      return Err(clock_error(h, m, s))
    }
    return Ok(
      Some(Clock::{
        hour: h,
        minute: m,
        second: s,
        precision: if has_sec {
          Precision::Second
        } else {
          Precision::Minute
        },
        carry_day: false,
      }),
    )
  }
  cur.pos = start
  // `H点...` / `H时...`
  match cur.read_number() {
    None => {
      cur.pos = start
      return Ok(None)
    }
    Some(hh) => {
      let mut unit_ok = false
      if cur.eat("点钟") {
        unit_ok = true
      } else if cur.eat("点") || cur.eat("时") {
        unit_ok = true
      }
      if !unit_ok {
        cur.pos = start
        return Ok(None)
      }
      cur.skip_spaces()
      let mut minute = 0
      let mut second = 0
      let mut precision = Precision::Hour
      if cur.eat("半") {
        minute = 30
        precision = Precision::Minute
      } else if cur.eat("一刻") {
        minute = 15
        precision = Precision::Minute
      } else if cur.eat("三刻") {
        minute = 45
        precision = Precision::Minute
      } else if cur.eat("整") {
        precision = Precision::Hour
      } else {
        let mut zero_prefix = false
        if cur.eat("零") {
          zero_prefix = true
        }
        match cur.read_number() {
          Some(mm) => {
            minute = mm
            precision = Precision::Minute
            let _ = cur.eat("分钟") || cur.eat("分")
            let sec_save = cur.pos
            match cur.read_number() {
              Some(ss) =>
                if cur.eat("秒钟") || cur.eat("秒") {
                  second = ss
                  precision = Precision::Second
                } else {
                  cur.pos = sec_save
                }
              None => ()
            }
          }
          None =>
            if zero_prefix {
              minute = 0
              precision = Precision::Minute
            } else {
              precision = Precision::Hour
            }
        }
      }
      if hh > 23 || minute > 59 || second > 59 {
        return Err(clock_error(hh, minute, second))
      }
      Ok(
        Some(Clock::{ hour: hh, minute, second, precision, carry_day: false, }),
      )
    }
  }
}

///|
fn apply_period(period : Period, clock : Clock) -> Result[Clock, ParseError] {
  let h = clock.hour
  let mut out_h = h
  let mut carry = clock.carry_day
  match period.kind {
    0 =>
      // 凌晨
      if h == 12 {
        out_h = 0
      } else if h <= 11 {
        out_h = h
      } else {
        return Err(clock_error(h, clock.minute, clock.second))
      }
    1 =>
      // 清晨/早晨/早上/上午
      if h <= 12 {
        out_h = h
      } else {
        return Err(clock_error(h, clock.minute, clock.second))
      }
    2 =>
      // 中午: 中午1点 = 13:00
      if h >= 1 && h <= 5 {
        out_h = h + 12
      } else {
        out_h = h
      }
    3 =>
      // 下午/傍晚
      if h >= 1 && h <= 11 {
        out_h = h + 12
      } else {
        out_h = h
      }
    4 =>
      // 晚上/夜里/夜晚
      if h >= 1 && h <= 11 {
        out_h = h + 12
      } else if h == 12 {
        out_h = 0
        carry = true
      } else {
        out_h = h
      }
    _ =>
      // 5: 半夜/午夜 — 1-5 点与 12 点都落在次日凌晨
      if h >= 1 && h <= 5 {
        out_h = h
        carry = true
      } else if h == 12 {
        out_h = 0
        carry = true
      } else {
        out_h = h
      }
  }
  Ok(Clock::{
    hour: out_h,
    minute: clock.minute,
    second: clock.second,
    precision: clock.precision,
    carry_day: carry,
  })
}

///|
fn try_parse_time(
  cur : Cursor,
  inherited : Period?,
) -> Result[Clock?, ParseError] {
  cur.skip_spaces()
  let start = cur.pos
  let explicit = match_period(cur)
  let period = match explicit {
    Some(p) => Some(p)
    None => inherited
  }
  let after_period = cur.pos
  match parse_clock(cur) {
    Err(e) => Err(e)
    Ok(Some(clock)) =>
      match period {
        Some(p) =>
          match apply_period(p, clock) {
            Ok(c) => Ok(Some(c))
            Err(e) => Err(e)
          }
        None => Ok(Some(clock))
      }
    Ok(None) => {
      cur.pos = after_period
      match period {
        Some(p) =>
          Ok(
            Some(Clock::{
              hour: p.default_hour,
              minute: p.default_minute,
              second: 0,
              precision: Precision::Period,
              carry_day: false,
            }),
          )
        None => {
          cur.pos = start
          Ok(None)
        }
      }
    }
  }
}

///|
/// `3小时后`, `两天后`, `一个半小时之后`, `30分钟前`.
/// Returns `None` (cursor restored) when the text is not a duration + 后/前.
fn try_duration_after(
  cur : Cursor,
  now : DateTime,
) -> Result[Resolved?, ParseError] {
  let start = cur.pos
  let mut total_seconds = 0
  let mut count = 0
  let mut keep_going = true
  while keep_going {
    let comp_start = cur.pos
    let mut num : Int32? = None
    let mut half = false
    if cur.eat("半") {
      half = true
    } else {
      num = cur.read_number()
    }
    if num == None && !half {
      cur.pos = comp_start
      keep_going = false
    } else {
      let _ = cur.eat("个")
      if num != None && !half && cur.eat("半") {
        half = true
      }
      let mut unit_seconds = 0
      let mut has_unit = true
      if cur.eat("秒钟") {
        unit_seconds = 1
      } else if cur.eat("秒") {
        unit_seconds = 1
      } else if cur.eat("分钟") {
        unit_seconds = 60
      } else if cur.eat("分") {
        unit_seconds = 60
      } else if cur.eat("小时") {
        unit_seconds = 3600
      } else if cur.eat("钟头") {
        unit_seconds = 3600
      } else if cur.eat("星期") {
        unit_seconds = 604800
      } else if cur.eat("礼拜") {
        unit_seconds = 604800
      } else if cur.eat("周") {
        unit_seconds = 604800
      } else if cur.eat("天") {
        unit_seconds = 86400
      } else {
        has_unit = false
      }
      if !has_unit {
        cur.pos = comp_start
        keep_going = false
      } else {
        let base = match num {
          Some(n) => n
          None => 0
        }
        let mut secs = base * unit_seconds
        if half {
          secs = secs + unit_seconds / 2
        }
        total_seconds = total_seconds + secs
        count = count + 1
      }
    }
  }
  if count == 0 {
    cur.pos = start
    return Ok(None)
  }
  cur.skip_spaces()
  let mut sign = 1
  let mut suffix_ok = true
  if cur.eat("之后") ||
    cur.eat("以后") ||
    cur.eat("过后") ||
    cur.eat("后") {
    sign = 1
  } else if cur.eat("之前") || cur.eat("以前") || cur.eat("前") {
    sign = -1
  } else {
    suffix_ok = false
  }
  if !suffix_ok {
    cur.pos = start
    return Ok(None)
  }
  cur.skip_spaces()
  let _ = cur.eat("的")
  cur.skip_spaces()
  let mut tail_clock : Clock? = None
  if !cur.eof() {
    match try_parse_time(cur, None) {
      Ok(Some(c)) => {
        tail_clock = Some(c)
        cur.skip_spaces()
        if !cur.eof() {
          return Err(
            ParseError::UnexpectedInput(
              cur.pos,
              rest_snippet(cur.chars, cur.pos),
            ),
          )
        }
      }
      Err(e) => return Err(e)
      Ok(None) =>
        return Err(
          ParseError::UnexpectedInput(cur.pos, rest_snippet(cur.chars, cur.pos)),
        )
    }
  }
  let base = now.add_seconds(sign * total_seconds)
  let dt = match tail_clock {
    Some(c) => {
      let d = base.add_days(if c.carry_day { 1 } else { 0 })
      DateTime::{
        year: d.year,
        month: d.month,
        day: d.day,
        hour: c.hour,
        minute: c.minute,
        second: c.second,
      }
    }
    None => base
  }
  let precision = match tail_clock {
    Some(c) => c.precision
    None =>
      if total_seconds % 60 != 0 {
        Precision::Second
      } else if total_seconds % 3600 == 0 {
        Precision::Hour
      } else {
        Precision::Minute
      }
  }
  let has_time = match tail_clock {
    Some(_) => true
    None => false
  }
  Ok(
    Some(Resolved::{
      datetime: dt,
      precision,
      has_date: false,
      has_time,
      explicit_year: false,
      rolled: false,
    }),
  )
}

///|
fn rest_snippet(chars : Array[Char], from : Int32) -> String {
  let out : Array[Char] = []
  let mut i = from
  while i < chars.length() && i < from + 12 {
    out.push(chars[i])
    i = i + 1
  }
  String::from_array(out)
}

///|
fn finish(
  pos : Int32,
  chars : Array[Char],
  date_part : DatePart?,
  clock : Clock?,
  now : DateTime,
) -> Result[Resolved, ParseError] {
  match (date_part, clock) {
    (Some(dp), Some(tp)) => {
      let d = dp.date
      let dt0 = DateTime::{
        year: d.year,
        month: d.month,
        day: d.day,
        hour: tp.hour,
        minute: tp.minute,
        second: tp.second,
      }
      let dt = if tp.carry_day { dt0.add_days(1) } else { dt0 }
      Ok(Resolved::{
        datetime: dt,
        precision: tp.precision,
        has_date: true,
        has_time: true,
        explicit_year: dp.explicit_year,
        rolled: dp.rolled,
      })
    }
    (Some(dp), None) =>
      match dp.period {
        Some(p) => {
          let d = dp.date
          let dt = DateTime::{
            year: d.year,
            month: d.month,
            day: d.day,
            hour: p.default_hour,
            minute: p.default_minute,
            second: 0,
          }
          Ok(Resolved::{
            datetime: dt,
            precision: Precision::Hour,
            has_date: true,
            has_time: true,
            explicit_year: dp.explicit_year,
            rolled: dp.rolled,
          })
        }
        None => {
          let d = dp.date
          Ok(Resolved::{
            datetime: DateTime::{
              year: d.year,
              month: d.month,
              day: d.day,
              hour: 9,
              minute: 0,
              second: 0,
            },
            precision: dp.precision,
            has_date: true,
            has_time: false,
            explicit_year: dp.explicit_year,
            rolled: dp.rolled,
          })
        }
      }
    (None, Some(tp)) => {
      let dt0 = DateTime::{
        year: now.year,
        month: now.month,
        day: now.day,
        hour: tp.hour,
        minute: tp.minute,
        second: tp.second,
      }
      let mut dt = if tp.carry_day { dt0.add_days(1) } else { dt0 }
      let reference = if tp.precision == Precision::Second {
        now
      } else {
        DateTime::{
          year: now.year,
          month: now.month,
          day: now.day,
          hour: now.hour,
          minute: now.minute,
          second: 0,
        }
      }
      let mut rolled = false
      if dt.is_before(reference) {
        dt = dt.add_days(1)
        rolled = true
      }
      Ok(Resolved::{
        datetime: dt,
        precision: tp.precision,
        has_date: false,
        has_time: true,
        explicit_year: false,
        rolled,
      })
    }
    (None, None) =>
      Err(ParseError::UnexpectedInput(pos, rest_snippet(chars, pos)))
  }
}

///|
/// Punctuation that may trail a phrase without changing its meaning.
fn is_trailing_punct(c : Char) -> Bool {
  c == '。' ||
  c == '．' ||
  c == '.' ||
  c == '！' ||
  c == '!' ||
  c == '？' ||
  c == '?' ||
  c == '～' ||
  c == '~'
}

///|
/// Resolve a Chinese time expression against `now`.
///
/// The whole input must be consumed; trailing unrecognised text is reported as
/// `UnexpectedInput`. Inputs that contain time-of-day information but no date
/// roll over to the next day when that moment has already passed relative to
/// `now` (`rolled = true`). Dates without a clock time default to 09:00:00
/// (`has_time = false`).
pub fn parse(text : String, now : DateTime) -> Result[Resolved, ParseError] {
  let raw = normalize(text)
  let mut n = raw.length()
  while n > 0 && is_trailing_punct(raw[n - 1]) {
    n = n - 1
  }
  let chars : Array[Char] = []
  let mut k = 0
  while k < n {
    chars.push(raw[k])
    k = k + 1
  }
  let cur = Cursor::new(chars)
  cur.skip_spaces()
  if cur.eof() {
    return Err(ParseError::EmptyInput)
  }
  match try_duration_after(cur, now) {
    Err(e) => return Err(e)
    Ok(Some(r)) => return Ok(r)
    Ok(None) => ()
  }
  cur.pos = 0
  cur.skip_spaces()
  let start = cur.pos
  match try_parse_date(cur, now) {
    Err(e) => return Err(e)
    Ok(dp) => {
      let inherited = match dp {
        Some(d) => d.period
        None => None
      }
      match try_parse_time(cur, inherited) {
        Err(e) => return Err(e)
        Ok(tp) => {
          cur.skip_spaces()
          if !cur.eof() {
            return Err(
              ParseError::UnexpectedInput(cur.pos, rest_snippet(chars, cur.pos)),
            )
          }
          finish(start, chars, dp, tp, now)
        }
      }
    }
  }
}
