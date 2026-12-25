///|
/// Value of a Chinese digit character (`一` = 1, `两` = 2, `〇` = 0 ...).
fn cn_digit_value(c : Char) -> Int32? {
  match c {
    '零' | '〇' => Some(0)
    '一' | '壹' => Some(1)
    '二' | '贰' | '两' | '兩' => Some(2)
    '三' | '叁' => Some(3)
    '四' | '肆' => Some(4)
    '五' | '伍' => Some(5)
    '六' | '陆' => Some(6)
    '七' | '柒' => Some(7)
    '八' | '捌' => Some(8)
    '九' | '玖' => Some(9)
    _ => None
  }
}

///|
/// Value of a Chinese unit character (`十` = 10 ... `万` = 10000).
fn cn_unit_value(c : Char) -> Int32? {
  match c {
    '十' | '拾' => Some(10)
    '百' | '佰' => Some(100)
    '千' | '仟' => Some(1000)
    '万' | '萬' => Some(10000)
    _ => None
  }
}

///|
/// Whether `c` is a character that can appear inside a Chinese numeral.
fn is_cn_numeral_char(c : Char) -> Bool {
  match cn_digit_value(c) {
    Some(_) => true
    None =>
      match cn_unit_value(c) {
        Some(_) => true
        None => false
      }
  }
}

///|
/// Parse a standard Chinese numeral such as `十`, `二十三`, `一百零五`,
/// `两千零二十六` or `十二万三千四百五十六`.
///
/// Only the standard reading is accepted (the colloquial `两百五` = 250 is
/// rejected). Returns `None` for anything malformed.
pub fn parse_chinese_int(s : String) -> Int32? {
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut total = 0
  let mut section = 0
  let mut number = 0
  let mut has_digit = false
  let mut saw_any = false
  let mut ended_with_zero = false
  for c in chars {
    match cn_digit_value(c) {
      Some(d) => {
        saw_any = true
        if d == 0 {
          // `零` is only a placeholder between units: it cannot open the
          // numeral or follow a bare digit.
          if has_digit ||
            (section == 0 && number == 0 && total == 0 && chars.length() > 1) {
            return None
          }
          ended_with_zero = true
        } else {
          ended_with_zero = false
          if has_digit {
            return None
          }
          number = d
          has_digit = true
        }
      }
      None =>
        match cn_unit_value(c) {
          Some(u) => {
            saw_any = true
            ended_with_zero = false
            if u == 10000 {
              if !has_digit && section == 0 && number == 0 {
                return None
              }
              let chunk = section + number
              if chunk == 0 {
                return None
              }
              total = total + chunk * 10000
              section = 0
              number = 0
              has_digit = false
            } else {
              if !has_digit {
                if u == 10 && section == 0 && number == 0 && total == 0 {
                  number = 1
                } else {
                  return None
                }
              }
              section = section + number * u
              number = 0
              has_digit = false
            }
          }
          None => return None
        }
    }
  }
  if !saw_any || (ended_with_zero && chars.length() > 1) {
    return None
  }
  // Reject the colloquial trailing-digit shorthand (`两百五`, `一百二`, `一万五`)
  // whose value is ambiguous; the standard reading requires `零` (`两百零五`).
  // A trailing digit after `十` is fine (`十一`, `二十三`).
  if chars.length() >= 2 {
    match cn_digit_value(chars[chars.length() - 1]) {
      Some(d) =>
        if d != 0 {
          match cn_unit_value(chars[chars.length() - 2]) {
            Some(10) => ()
            Some(_) => return None
            None => ()
          }
        }
      None => ()
    }
  }
  Some(total + section + number)
}

///|
/// Parse a digit-by-digit reading such as `二〇二六` or `二零二六` (used for
/// years and codes). Returns `None` if any character is not a digit.
pub fn parse_chinese_digits(s : String) -> Int32? {
  let chars = s.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut value = 0
  for c in chars {
    match cn_digit_value(c) {
      Some(d) => value = value * 10 + d
      None => return None
    }
  }
  Some(value)
}
