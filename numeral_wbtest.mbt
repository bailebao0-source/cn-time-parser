///|
fn show_int(v : Int32?) -> String {
  match v {
    Some(n) => n.to_string()
    None => "None"
  }
}

///|
test "standard Chinese numerals" {
  let cases : Array[(String, String)] = [
    ("零", "0"),
    ("一", "1"),
    ("二", "2"),
    ("两", "2"),
    ("九", "9"),
    ("十", "10"),
    ("十一", "11"),
    ("十五", "15"),
    ("二十", "20"),
    ("二十三", "23"),
    ("三十", "30"),
    ("一百", "100"),
    ("一百零五", "105"),
    ("一百一十", "110"),
    ("一百二十三", "123"),
    ("两千", "2000"),
    ("两千零二十六", "2026"),
    ("一千零一", "1001"),
    ("一万", "10000"),
    ("十二万三千四百五十六", "123456"),
    ("拾", "10"),
    ("壹佰贰拾叁", "123"),
  ]
  for c in cases {
    let (input, expected) = c
    inspect(
      input + " => " + show_int(parse_chinese_int(input)),
      content=input + " => " + expected,
    )
  }
}

///|
test "non-standard or malformed Chinese numerals are rejected" {
  let cases : Array[String] = [
    "", "十十", "一二", "百", "万", "零十", "两两百", "两百五", "一百二",
    "一万五", "一千零", "abc", "十5",
  ]
  for input in cases {
    inspect(
      input + " => " + show_int(parse_chinese_int(input)),
      content=input + " => None",
    )
  }
}

///|
test "digit-by-digit Chinese numbers" {
  let cases : Array[(String, String)] = [
    ("二〇二六", "2026"),
    ("二零二六", "2026"),
    ("一九九八", "1998"),
    ("二一一", "211"),
    ("零", "0"),
    ("三三三三", "3333"),
  ]
  for c in cases {
    let (input, expected) = c
    inspect(
      input + " => " + show_int(parse_chinese_digits(input)),
      content=input + " => " + expected,
    )
  }
  let bad : Array[String] = ["", "二十", "2 0", "abc", "二0"]
  for input in bad {
    inspect(
      input + " => " + show_int(parse_chinese_digits(input)),
      content=input + " => None",
    )
  }
}
