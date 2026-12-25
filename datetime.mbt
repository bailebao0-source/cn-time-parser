///|
/// A timezone-free wall-clock date-time in the proleptic Gregorian calendar.
///
/// `cn-time-parser` never touches time zones: it resolves expressions against
/// the `now` value given by the caller and returns plain wall-clock fields.
#derive(Eq, Debug)
pub(all) struct DateTime {
  year : Int32
  month : Int32
  day : Int32
  hour : Int32
  minute : Int32
  second : Int32
}

///|
/// Whether `year` is a leap year in the proleptic Gregorian calendar.
pub fn is_leap_year(year : Int32) -> Bool {
  year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

///|
/// Number of days in `month` of `year`; returns 0 for an invalid month.
pub fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Whether `(year, month, day)` is a real calendar date.
pub fn is_valid_date(year : Int32, month : Int32, day : Int32) -> Bool {
  year >= 1 &&
  year <= 9999 &&
  month >= 1 &&
  month <= 12 &&
  day >= 1 &&
  day <= days_in_month(year, month)
}

///|
/// Days since 1970-01-01 (may be negative).
fn civil_days(year : Int32, month : Int32, day : Int32) -> Int32 {
  let y = if month <= 2 { year - 1 } else { year }
  let era = y / 400
  let yoe = y - era * 400
  let mp = month + (if month > 2 { -3 } else { 9 })
  let doy = (153 * mp + 2) / 5 + day - 1
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468
}

///|
/// Inverse of `civil_days`: returns `(year, month, day)`.
fn civil_from_days(days : Int32) -> (Int32, Int32, Int32) {
  let z = days + 719468
  let era = z / 146097
  let doe = z - era * 146097
  let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let y = yoe + era * 400
  let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp = (5 * doy + 2) / 153
  let d = doy - (153 * mp + 2) / 5 + 1
  let m = if mp < 10 { mp + 3 } else { mp - 9 }
  let y = if m <= 2 { y + 1 } else { y }
  (y, m, d)
}

///|
/// ISO weekday of a day number: Monday = 1, ..., Sunday = 7.
fn iso_weekday_of_days(days : Int32) -> Int32 {
  let w = (days + 3) % 7
  (if w < 0 { w + 7 } else { w }) + 1
}

///|
/// ISO weekday of this date: Monday = 1, ..., Sunday = 7.
pub fn DateTime::weekday(self : DateTime) -> Int32 {
  iso_weekday_of_days(civil_days(self.year, self.month, self.day))
}

///|
/// `"周一"` ... `"周日"`.
pub fn DateTime::weekday_cn(self : DateTime) -> String {
  match self.weekday() {
    1 => "周一"
    2 => "周二"
    3 => "周三"
    4 => "周四"
    5 => "周五"
    6 => "周六"
    _ => "周日"
  }
}

///|
fn pad2(n : Int32) -> String {
  if n < 10 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
fn pad4(n : Int32) -> String {
  if n < 10 {
    "000" + n.to_string()
  } else if n < 100 {
    "00" + n.to_string()
  } else if n < 1000 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
/// `"YYYY-MM-DD HH:MM:SS"`.
pub fn DateTime::format(self : DateTime) -> String {
  pad4(self.year) +
  "-" +
  pad2(self.month) +
  "-" +
  pad2(self.day) +
  " " +
  pad2(self.hour) +
  ":" +
  pad2(self.minute) +
  ":" +
  pad2(self.second)
}

///|
/// `"YYYY-MM-DDTHH:MM:SS"` (no timezone suffix).
pub fn DateTime::format_iso(self : DateTime) -> String {
  pad4(self.year) +
  "-" +
  pad2(self.month) +
  "-" +
  pad2(self.day) +
  "T" +
  pad2(self.hour) +
  ":" +
  pad2(self.minute) +
  ":" +
  pad2(self.second)
}

///|
/// Days since the epoch of this date.
fn DateTime::day_number(self : DateTime) -> Int32 {
  civil_days(self.year, self.month, self.day)
}

///|
/// Build a `DateTime` from a day number and a time of day.
fn datetime_of_day_number(
  days : Int32,
  hour : Int32,
  minute : Int32,
  second : Int32,
) -> DateTime {
  let (year, month, day) = civil_from_days(days)
  { year, month, day, hour, minute, second, }
}

///|
/// Shift the date part by `n` days, keeping the time of day.
pub fn DateTime::add_days(self : DateTime, n : Int32) -> DateTime {
  datetime_of_day_number(
    self.day_number() + n,
    self.hour,
    self.minute,
    self.second,
  )
}

///|
/// Shift by `secs` seconds (may be negative).
pub fn DateTime::add_seconds(self : DateTime, secs : Int32) -> DateTime {
  let day_len = 86400
  let total = self.hour * 3600 + self.minute * 60 + self.second + secs
  let mut carry = total / day_len
  let mut rem = total % day_len
  if rem < 0 {
    rem = rem + day_len
    carry = carry - 1
  }
  datetime_of_day_number(
    self.day_number() + carry,
    rem / 3600,
    rem % 3600 / 60,
    rem % 60,
  )
}

///|
/// Compare two datetimes: -1 if `self` is earlier, 0 if equal, 1 if later.
pub fn DateTime::compare_to(self : DateTime, other : DateTime) -> Int32 {
  let a = [self.year, self.month, self.day, self.hour, self.minute, self.second]
  let b = [
    other.year,
    other.month,
    other.day,
    other.hour,
    other.minute,
    other.second,
  ]
  let mut i = 0
  let mut result = 0
  while i < 6 && result == 0 {
    if a[i] < b[i] {
      result = -1
    } else if a[i] > b[i] {
      result = 1
    }
    i = i + 1
  }
  result
}

///|
/// Whether `self` is strictly earlier than `other` (second precision).
pub fn DateTime::is_before(self : DateTime, other : DateTime) -> Bool {
  self.compare_to(other) < 0
}

///|
/// Whether `self` is later than or equal to `other`.
pub fn DateTime::is_at_or_after(self : DateTime, other : DateTime) -> Bool {
  self.compare_to(other) >= 0
}

///|
/// Convert Unix milliseconds to a wall-clock `DateTime` at a fixed UTC offset
/// given in minutes (for example `480` for UTC+08:00).
pub fn DateTime::from_unix_ms(ms : Int64, offset_minutes : Int32) -> DateTime {
  let total_seconds = ms / 1000 + offset_minutes.to_int64() * 60
  let mut day_count = (total_seconds / 86400).to_int()
  let mut rem = (total_seconds % 86400).to_int()
  if rem < 0 {
    rem = rem + 86400
    day_count = day_count - 1
  }
  datetime_of_day_number(day_count, rem / 3600, rem % 3600 / 60, rem % 60)
}

///|
/// Interpret this wall-clock time at a fixed UTC offset (in minutes, e.g. 480
/// for UTC+08:00) and return seconds since the Unix epoch.
pub fn DateTime::to_unix_seconds(
  self : DateTime,
  offset_minutes : Int32,
) -> Int64 {
  let days = civil_days(self.year, self.month, self.day)
  days.to_int64() * 86400L +
  self.hour.to_int64() * 3600L +
  self.minute.to_int64() * 60L +
  self.second.to_int64() -
  offset_minutes.to_int64() * 60L
}
