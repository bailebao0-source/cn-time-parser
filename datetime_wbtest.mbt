///|
fn dt(
  year : Int32,
  month : Int32,
  day : Int32,
  hour : Int32,
  minute : Int32,
  second : Int32,
) -> DateTime {
  DateTime::{ year, month, day, hour, minute, second, }
}

///|
test "leap years and month lengths" {
  inspect(is_leap_year(2024), content="true")
  inspect(is_leap_year(2026), content="false")
  inspect(is_leap_year(2000), content="true")
  inspect(is_leap_year(1900), content="false")
  inspect(is_leap_year(2100), content="false")
  inspect(days_in_month(2026, 2), content="28")
  inspect(days_in_month(2024, 2), content="29")
  inspect(days_in_month(2026, 4), content="30")
  inspect(days_in_month(2026, 12), content="31")
}

///|
test "date validation" {
  inspect(is_valid_date(2026, 12, 25), content="true")
  inspect(is_valid_date(2024, 2, 29), content="true")
  inspect(is_valid_date(2026, 2, 29), content="false")
  inspect(is_valid_date(2026, 13, 1), content="false")
  inspect(is_valid_date(2026, 0, 1), content="false")
  inspect(is_valid_date(2026, 1, 0), content="false")
  inspect(is_valid_date(2026, 4, 31), content="false")
}

///|
test "weekday of known dates" {
  // 2026-12-25 is a Friday.
  inspect(dt(2026, 12, 25, 0, 0, 0).weekday(), content="5")
  inspect(dt(2026, 12, 25, 0, 0, 0).weekday_cn(), content="周五")
  inspect(dt(2026, 12, 27, 0, 0, 0).weekday(), content="7")
  inspect(dt(2026, 12, 27, 0, 0, 0).weekday_cn(), content="周日")
  inspect(dt(2026, 12, 28, 0, 0, 0).weekday(), content="1")
  inspect(dt(2026, 12, 28, 0, 0, 0).weekday_cn(), content="周一")
  inspect(dt(2024, 2, 29, 0, 0, 0).weekday_cn(), content="周四")
  inspect(dt(2000, 1, 1, 0, 0, 0).weekday_cn(), content="周六")
}

///|
test "add_days crosses month and year boundaries" {
  inspect(
    dt(2026, 12, 31, 9, 0, 0).add_days(1).format(),
    content="2027-01-01 09:00:00",
  )
  inspect(
    dt(2026, 3, 1, 9, 0, 0).add_days(-1).format(),
    content="2026-02-28 09:00:00",
  )
  inspect(
    dt(2024, 3, 1, 9, 0, 0).add_days(-1).format(),
    content="2024-02-29 09:00:00",
  )
  inspect(
    dt(2026, 12, 25, 9, 0, 0).add_days(10).format(),
    content="2027-01-04 09:00:00",
  )
  inspect(
    dt(2026, 12, 25, 9, 0, 0).add_days(-25).format(),
    content="2026-11-30 09:00:00",
  )
}

///|
test "add_seconds crosses day boundaries in both directions" {
  inspect(
    dt(2026, 12, 25, 23, 59, 30).add_seconds(60).format(),
    content="2026-12-26 00:00:30",
  )
  inspect(
    dt(2026, 12, 26, 0, 0, 10).add_seconds(-30).format(),
    content="2026-12-25 23:59:40",
  )
  inspect(
    dt(2026, 12, 25, 21, 43, 10).add_seconds(45).format(),
    content="2026-12-25 21:43:55",
  )
  inspect(
    dt(2026, 12, 31, 23, 0, 0).add_seconds(7200).format(),
    content="2027-01-01 01:00:00",
  )
  inspect(
    dt(2026, 1, 1, 0, 30, 0).add_seconds(-5400).format(),
    content="2025-12-31 23:00:00",
  )
}

///|
test "formatting pads to fixed width" {
  inspect(dt(2026, 1, 5, 8, 7, 9).format(), content="2026-01-05 08:07:09")
  inspect(dt(2026, 1, 5, 8, 7, 9).format_iso(), content="2026-01-05T08:07:09")
  inspect(dt(5, 11, 30, 0, 0, 0).format(), content="0005-11-30 00:00:00")
  inspect(dt(999, 12, 31, 23, 59, 59).format(), content="0999-12-31 23:59:59")
}

///|
test "unix time conversion at a fixed offset" {
  inspect(dt(1970, 1, 1, 0, 0, 0).to_unix_seconds(0), content="0")
  inspect(dt(1970, 1, 1, 8, 0, 0).to_unix_seconds(480), content="0")
  inspect(
    dt(2026, 12, 26, 15, 30, 0).to_unix_seconds(480),
    content="1798270200",
  )
  inspect(dt(1969, 12, 31, 23, 59, 59).to_unix_seconds(0), content="-1")
  inspect(DateTime::from_unix_ms(0L, 0).format(), content="1970-01-01 00:00:00")
  inspect(
    DateTime::from_unix_ms(0L, 480).format(),
    content="1970-01-01 08:00:00",
  )
  inspect(
    DateTime::from_unix_ms(1798270200000L, 480).format(),
    content="2026-12-26 15:30:00",
  )
  inspect(
    DateTime::from_unix_ms(-1000L, 0).format(),
    content="1969-12-31 23:59:59",
  )
  inspect(
    DateTime::from_unix_ms(-1000L, 480).format(),
    content="1970-01-01 07:59:59",
  )
}

///|
test "comparison helpers" {
  let early = dt(2026, 12, 25, 21, 43, 10)
  let late = dt(2026, 12, 26, 0, 0, 0)
  inspect(early.compare_to(early), content="0")
  inspect(early.compare_to(late), content="-1")
  inspect(late.compare_to(early), content="1")
  inspect(early.is_before(late), content="true")
  inspect(early.is_before(early), content="false")
  inspect(early.is_at_or_after(early), content="true")
  inspect(early.is_at_or_after(late), content="false")
}
