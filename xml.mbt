///|
/// XML 文本转义。
///
/// 按 XML 1.0 规范，文本节点中 `<`、`>`、`&` 必须转义，
/// 属性值中额外需要转义引号。这里统一处理五种字符，
/// 保证生成的内容是良构（well-formed）XML。
///
/// ```moonbit nocheck
/// xml_escape("a<b & c")  // "a&lt;b &amp; c"
/// ```
pub fn xml_escape(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    match c {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      '\'' => sb.write_string("&apos;")
      _ => sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// XML 声明头。
///
/// `standalone="yes"` 表示文档不依赖外部 DTD，
/// 这是 OOXML 文件的常规写法。
pub fn xml_declaration() -> String {
  "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
}

///|
/// 转义基本字符。
test "xml_escape 基本字符" {
  assert_eq(xml_escape("a<b"), "a&lt;b")
  assert_eq(xml_escape("a>b"), "a&gt;b")
  assert_eq(xml_escape("a&b"), "a&amp;b")
  assert_eq(xml_escape("a\"b"), "a&quot;b")
  assert_eq(xml_escape("a'b"), "a&apos;b")
}

///|
/// 无需转义的文本应原样返回。
test "xml_escape 无变化" {
  assert_eq(xml_escape("hello"), "hello")
  assert_eq(xml_escape("中文测试"), "中文测试")
  assert_eq(xml_escape(""), "")
}

///|
/// `&` 必须最先转义，否则会把 `&lt;` 里的 `&` 再转一次，
/// 产生 `&amp;lt;` 这样的双重转义错误。
test "xml_escape 避免双重转义" {
  assert_eq(xml_escape("&lt;"), "&amp;lt;")
  assert_eq(xml_escape("&amp;"), "&amp;amp;")
}

///|
/// 多个特殊字符混合。
test "xml_escape 混合" {
  assert_eq(
    xml_escape("<tag attr=\"v\">&</tag>"),
    "&lt;tag attr=&quot;v&quot;&gt;&amp;&lt;/tag&gt;",
  )
}
