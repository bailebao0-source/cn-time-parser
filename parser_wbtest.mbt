///|
/// A fixed reference moment: Friday, 2026-12-25 21:43:10.
let fixed_now : DateTime = {
  year: 2026,
  month: 12,
  day: 25,
  hour: 21,
  minute: 43,
  second: 10,
}

///|
/// A fixed Sunday morning reference moment: 2026-12-27 10:00:00.
let sunday_now : DateTime = {
  year: 2026,
  month: 12,
  day: 27,
  hour: 10,
  minute: 0,
  second: 0,
}

///|
/// Compact one-line summary: `ISO|weekday|precision|flags`, where the flags
/// are `d`(has date) `t`(has time) `y`(explicit year) `r`(rolled over).
fn summary(r : Result[Resolved, ParseError]) -> String {
  match r {
    Ok(v) => {
      let flags = "d" +
        (if v.has_date { "1" } else { "0" }) +
        "t" +
        (if v.has_time { "1" } else { "0" }) +
        "y" +
        (if v.explicit_year { "1" } else { "0" }) +
        "r" +
        (if v.rolled { "1" } else { "0" })
      v.datetime.format_iso() +
      "|" +
      v.datetime.weekday_cn() +
      "|" +
      v.precision.name() +
      "|" +
      flags
    }
    Err(e) => "ERR " + e.message()
  }
}

///|
fn check_table(cases : Array[(String, String)], now : DateTime) -> Unit raise {
  for c in cases {
    let (input, expected) = c
    inspect(
      input + " => " + summary(parse(input, now)),
      content=input + " => " + expected,
    )
  }
}

///|
test "relative days and fused evening/morning words" {
  let cases : Array[(String, String)] = [
    ("明天", "2026-12-26T09:00:00|周六|day|d1t0y0r0"),
    ("明日", "2026-12-26T09:00:00|周六|day|d1t0y0r0"),
    ("后天", "2026-12-27T09:00:00|周日|day|d1t0y0r0"),
    ("大后天", "2026-12-28T09:00:00|周一|day|d1t0y0r0"),
    ("昨天", "2026-12-24T09:00:00|周四|day|d1t0y0r0"),
    ("前天", "2026-12-23T09:00:00|周三|day|d1t0y0r0"),
    ("今天", "2026-12-25T09:00:00|周五|day|d1t0y0r0"),
    ("今晚", "2026-12-25T20:00:00|周五|period|d1t1y0r0"),
    ("明晚", "2026-12-26T20:00:00|周六|period|d1t1y0r0"),
    ("昨晚", "2026-12-24T20:00:00|周四|period|d1t1y0r0"),
    ("明早", "2026-12-26T08:00:00|周六|period|d1t1y0r0"),
    // The fused word supplies the period for a following clock time.
    ("今晚8点", "2026-12-25T20:00:00|周五|hour|d1t1y0r0"),
    ("今晚八点半", "2026-12-25T20:30:00|周五|minute|d1t1y0r0"),
    ("明晚8点", "2026-12-26T20:00:00|周六|hour|d1t1y0r0"),
    ("明早9点半", "2026-12-26T09:30:00|周六|minute|d1t1y0r0"),
    ("昨晚8点", "2026-12-24T20:00:00|周四|hour|d1t1y0r0"),
  ]
  check_table(cases, fixed_now)
}

///|
test "midnight carry from a fused evening word" {
  let cases : Array[(String, String)] = [
    ("今晚12点", "2026-12-26T00:00:00|周六|hour|d1t1y0r0"),
    ("明晚12点", "2026-12-27T00:00:00|周日|hour|d1t1y0r0"),
  ]
  check_table(cases, fixed_now)
}

///|
test "clock times with and without dates" {
  let cases : Array[(String, String)] = [
    ("明天上午10点", "2026-12-26T10:00:00|周六|hour|d1t1y0r0"),
    ("明天下午三点半", "2026-12-26T15:30:00|周六|minute|d1t1y0r0"),
    ("明天15:30", "2026-12-26T15:30:00|周六|minute|d1t1y0r0"),
    ("明天三点", "2026-12-26T03:00:00|周六|hour|d1t1y0r0"),
    ("周五下午5点", "2026-12-25T17:00:00|周五|hour|d1t1y0r0"),
    ("明天下午3点！", "2026-12-26T15:00:00|周六|hour|d1t1y0r0"),
    ("明天下午三点半。", "2026-12-26T15:30:00|周六|minute|d1t1y0r0"),
  ]
  check_table(cases, fixed_now)
}

///|
test "time-only expressions roll over to the next day once passed" {
  let cases : Array[(String, String)] = [
    ("下午3点", "2026-12-26T15:00:00|周六|hour|d0t1y0r1"),
    ("上午9点", "2026-12-26T09:00:00|周六|hour|d0t1y0r1"),
    ("9点", "2026-12-26T09:00:00|周六|hour|d0t1y0r1"),
    ("9点30", "2026-12-26T09:30:00|周六|minute|d0t1y0r1"),
    ("9点30分15秒", "2026-12-26T09:30:15|周六|second|d0t1y0r1"),
    ("3:30", "2026-12-26T03:30:00|周六|minute|d0t1y0r1"),
    ("三点一刻", "2026-12-26T03:15:00|周六|minute|d0t1y0r1"),
    ("三点三刻", "2026-12-26T03:45:00|周六|minute|d0t1y0r1"),
    ("三点零五分", "2026-12-26T03:05:00|周六|minute|d0t1y0r1"),
    ("十五点二十分", "2026-12-26T15:20:00|周六|minute|d0t1y0r1"),
    ("晚上八点半", "2026-12-26T20:30:00|周六|minute|d0t1y0r1"),
    ("凌晨2点", "2026-12-26T02:00:00|周六|hour|d0t1y0r1"),
    ("中午1点", "2026-12-26T13:00:00|周六|hour|d0t1y0r1"),
    ("中午12点", "2026-12-26T12:00:00|周六|hour|d0t1y0r1"),
    ("下午15点", "2026-12-26T15:00:00|周六|hour|d0t1y0r1"),
    ("半夜", "2026-12-26T00:00:00|周六|period|d0t1y0r1"),
    ("傍晚", "2026-12-26T18:00:00|周六|period|d0t1y0r1"),
  ]
  check_table(cases, fixed_now)
}

///|
test "weekday expressions" {
  let cases : Array[(String, String)] = [
    ("周三", "2026-12-30T09:00:00|周三|day|d1t0y0r0"),
    ("下周三", "2026-12-30T09:00:00|周三|day|d1t0y0r0"),
    ("下下周三", "2027-01-06T09:00:00|周三|day|d1t0y0r0"),
    ("上周三", "2026-12-16T09:00:00|周三|day|d1t0y0r0"),
    ("星期五", "2026-12-25T09:00:00|周五|day|d1t0y0r0"),
    ("这周五", "2026-12-25T09:00:00|周五|day|d1t0y0r0"),
    ("周天", "2026-12-27T09:00:00|周日|day|d1t0y0r0"),
    ("本周日", "2026-12-27T09:00:00|周日|day|d1t0y0r0"),
    ("周末", "2026-12-26T09:00:00|周六|day|d1t0y0r0"),
  ]
  check_table(cases, fixed_now)
}

///|
test "weekday expressions when today is Sunday" {
  let cases : Array[(String, String)] = [
    ("周日", "2026-12-27T09:00:00|周日|day|d1t0y0r0"),
    ("周一", "2026-12-28T09:00:00|周一|day|d1t0y0r0"),
    ("本周一", "2026-12-21T09:00:00|周一|day|d1t0y0r0"),
    ("下周一", "2026-12-28T09:00:00|周一|day|d1t0y0r0"),
    ("下周三", "2026-12-30T09:00:00|周三|day|d1t0y0r0"),
    ("周日 下午3点", "2026-12-27T15:00:00|周日|hour|d1t1y0r0"),
  ]
  check_table(cases, sunday_now)
}

///|
test "month-day, month and explicit years" {
  let cases : Array[(String, String)] = [
    ("12月25日", "2026-12-25T09:00:00|周五|day|d1t0y0r0"),
    ("12月24日", "2027-12-24T09:00:00|周五|day|d1t0y0r1"),
    ("2月29日", "2028-02-29T09:00:00|周二|day|d1t0y0r1"),
    ("1月1日", "2027-01-01T09:00:00|周五|day|d1t0y0r1"),
    ("12月", "2026-12-01T09:00:00|周二|month|d1t0y0r0"),
    ("11月", "2027-11-01T09:00:00|周一|month|d1t0y0r1"),
    ("25号", "2026-12-25T09:00:00|周五|day|d1t0y0r0"),
    ("26号", "2026-12-26T09:00:00|周六|day|d1t0y0r0"),
    ("5号", "2027-01-05T09:00:00|周二|day|d1t0y0r1"),
    ("31号", "2026-12-31T09:00:00|周四|day|d1t0y0r0"),
    ("2027年1月5日", "2027-01-05T09:00:00|周二|day|d1t0y1r0"),
    ("二〇二七年一月五日", "2027-01-05T09:00:00|周二|day|d1t0y1r0"),
    ("2026年", "2026-01-01T09:00:00|周四|year|d1t0y1r0"),
    ("2027年3月", "2027-03-01T09:00:00|周一|month|d1t0y1r0"),
    ("2027-01-05 08:30", "2027-01-05T08:30:00|周二|minute|d1t1y1r0"),
    ("2027/01/05", "2027-01-05T09:00:00|周二|day|d1t0y1r0"),
    ("2026年12月25日 21:43", "2026-12-25T21:43:00|周五|minute|d1t1y1r0"),
  ]
  check_table(cases, fixed_now)
}

///|
test "durations before and after now" {
  let cases : Array[(String, String)] = [
    ("3小时后", "2026-12-26T00:43:10|周六|hour|d0t0y0r0"),
    ("1小时后", "2026-12-25T22:43:10|周五|hour|d0t0y0r0"),
    ("两天后", "2026-12-27T21:43:10|周日|hour|d0t0y0r0"),
    ("一个半小时后", "2026-12-25T23:13:10|周五|minute|d0t0y0r0"),
    ("半小时后", "2026-12-25T22:13:10|周五|minute|d0t0y0r0"),
    ("30分钟前", "2026-12-25T21:13:10|周五|minute|d0t0y0r0"),
    ("2周后", "2027-01-08T21:43:10|周五|hour|d0t0y0r0"),
    ("3天前", "2026-12-22T21:43:10|周二|hour|d0t0y0r0"),
    ("45秒后", "2026-12-25T21:43:55|周五|second|d0t0y0r0"),
  ]
  check_table(cases, fixed_now)
}

///|
test "duration followed by a clock time" {
  let cases : Array[(String, String)] = [
    ("2天后下午3点", "2026-12-27T15:00:00|周日|hour|d0t1y0r0"),
    (
      "两天后的下午三点半", "2026-12-27T15:30:00|周日|minute|d0t1y0r0",
    ),
    ("2天后晚上12点", "2026-12-28T00:00:00|周一|hour|d0t1y0r0"),
  ]
  check_table(cases, fixed_now)
}

///|
test "fullwidth input and extra spaces are normalised" {
  let cases : Array[(String, String)] = [
    (
      "２０２６年１２月３１日", "2026-12-31T09:00:00|周四|day|d1t0y1r0",
    ),
    (" 明天 下午三点 ", "2026-12-26T15:00:00|周六|hour|d1t1y0r0"),
    ("１５：３０", "2026-12-26T15:30:00|周六|minute|d0t1y0r1"),
  ]
  check_table(cases, fixed_now)
}

///|
test "invalid input produces clear Chinese error messages" {
  let cases : Array[(String, String)] = [
    ("", "输入为空"),
    ("   ", "输入为空"),
    ("25:00", "不是有效的时刻：25:00:00"),
    ("24点", "不是有效的时刻：24:00:00"),
    ("4点60分", "不是有效的时刻：4:60:00"),
    ("晚上25点", "不是有效的时刻：25:00:00"),
    ("13月5日", "月份超出范围：13"),
    ("2026年13月1日", "月份超出范围：13"),
    ("2月30日", "不是有效的日期：2026-2-30"),
    ("2027年2月29日", "不是有效的日期：2027-2-29"),
    ("0号", "不是有效的日期：2026-12-0"),
    ("32号", "不是有效的日期：2026-12-32"),
    ("胡说", "第1个字符起无法识别：「胡说」"),
    ("明天见", "第3个字符起无法识别：「见」"),
    ("30分钟后见", "第6个字符起无法识别：「见」"),
  ]
  for c in cases {
    let (input, expected) = c
    let actual = match parse(input, fixed_now) {
      Ok(_) => "ERR 意外成功"
      Err(e) => e.message()
    }
    inspect(input + " => " + actual, content=input + " => " + expected)
  }
}

///|
fn error_kind(r : Result[Resolved, ParseError]) -> String {
  match r {
    Ok(_) => "Ok"
    Err(EmptyInput) => "EmptyInput"
    Err(InvalidMonth(_)) => "InvalidMonth"
    Err(InvalidDate(_, _, _)) => "InvalidDate"
    Err(InvalidTime(_)) => "InvalidTime"
    Err(UnexpectedInput(_, _)) => "UnexpectedInput"
  }
}

///|
test "error variants" {
  let cases : Array[(String, String)] = [
    ("", "EmptyInput"),
    ("   ", "EmptyInput"),
    ("13月5日", "InvalidMonth"),
    ("2月30日", "InvalidDate"),
    ("25:00", "InvalidTime"),
    ("胡说", "UnexpectedInput"),
    ("30分钟后见", "UnexpectedInput"),
  ]
  for c in cases {
    let (input, expected) = c
    inspect(
      input + " => " + error_kind(parse(input, fixed_now)),
      content=input + " => " + expected,
    )
  }
}
