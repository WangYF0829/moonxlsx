///|
/// XLSX 单元格值类型。
///
/// OOXML 规范（ECMA-376 Part 1, §18.3.1.4）把单元格值分成几类，
/// 每类对应 `t`（type）属性的不同取值。这里覆盖最常用的四种：
///
/// | 变体 | `t` 属性 | 存储位置 | 说明 |

///|---|---|---|---|

///| `Text` | `inlineStr` | `<is><t>` | 内联字符串，不依赖共享字符串表 |

///| `Number` | 省略 | `<v>` | 数值，Excel 按数值处理 |

///| `Bool` | `b` | `<v>` | 布尔，`0` / `1` |

///|
/// `Empty` | 省略 | 无 `<v>` | 空单元格 |
///
/// ## 为什么用 inlineStr 而不是 sharedStrings
///
/// 共享字符串表（`t="s"`）是 Excel 自己的默认做法，能压缩重复字符串，
/// 但要求额外维护 `xl/sharedStrings.xml` 并做索引映射。
/// `inlineStr` 是规范明确支持的替代方案，Excel / LibreOffice /
/// Python openpyxl 都能正常读取，且**省掉一张表的维护**。
/// 对生成场景（重复字符串不多）这是更简洁的选择。
#derive(Eq, Debug)
pub enum CellValue {
  /// 文本
  Text(String)
  /// 数值（双精度）
  Number(Double)
  /// 布尔
  Bool(Bool)
  /// 空单元格
  Empty
}

///|
/// 文本单元格的构造器。
///
/// 库外使用时写 `@lib.text("张三")`，不需要直接构造 `CellValue` 枚举
/// —— MoonBit 不允许通过包名前缀构造只读枚举的变体。
pub fn text(value : String) -> CellValue {
  Text(value)
}

///|
/// 数值单元格的构造器。
pub fn number(value : Double) -> CellValue {
  Number(value)
}

///|
/// 布尔单元格的构造器。
pub fn bool(value : Bool) -> CellValue {
  Bool(value)
}

///|
/// 空单元格的构造器。
pub fn empty() -> CellValue {
  Empty
}

///|
/// 一个单元格：列索引 + 值。
///
/// 列索引从 0 开始（0 = A 列），行号从 1 开始（与 Excel 一致）。
#derive(Eq)
pub struct Cell {
  /// 列索引，0 = A
  col : Int32
  /// 单元格值
  value : CellValue
}

///|
/// 创建文本单元格。
pub fn Cell::text(col : Int32, value : String) -> Cell {
  { col, value: Text(value), }
}

///|
/// 创建数值单元格。
pub fn Cell::number(col : Int32, value : Double) -> Cell {
  { col, value: Number(value), }
}

///|
/// 创建布尔单元格。
pub fn Cell::bool(col : Int32, value : Bool) -> Cell {
  { col, value: Bool(value), }
}

///|
/// 创建空单元格。
pub fn Cell::empty(col : Int32) -> Cell {
  { col, value: Empty, }
}

///|
/// 一行数据：行号 + 单元格列表。
///
/// 行号从 1 开始，与 Excel 一致。
#derive(Eq)
pub struct Row {
  /// 行号，从 1 开始
  index : Int32
  /// 该行的单元格
  cells : Array[Cell]
}

///|
/// 创建一行。
pub fn Row::new(index : Int32, cells : Array[Cell]) -> Row {
  { index, cells, }
}

///|
/// 便捷构造：由二维数据创建行，列号自动递增。
///
/// ```moonbit nocheck
/// Row::from_values(1, [Text("姓名"), Text("分数")])
/// ```
pub fn Row::from_values(index : Int32, values : Array[CellValue]) -> Row {
  let cells : Array[Cell] = []
  for i = 0; i < values.length(); i = i + 1 {
    cells.push({ col: i, value: values[i], })
  }
  { index, cells, }
}

///|
/// 把列索引转成 Excel 列名（0 → A，25 → Z，26 → AA）。
///
/// 采用标准的 26 进制「双射」转换：没有 0 这个数字，
/// 所以每轮先减 1 再取模。
pub fn col_to_name(col : Int32) -> String {
  let sb = StringBuilder()
  let mut n = col + 1
  while n > 0 {
    let rem = (n - 1) % 26
    sb.write_char((65 + rem).unsafe_to_char())
    n = (n - 1) / 26
  }
  // 上面是从低位到高位收集的，需要反转
  reverse_string(sb.to_string())
}

///|
/// 反转字符串。
fn reverse_string(s : String) -> String {
  let chars = s.to_array()
  let mut i = 0
  let mut j = chars.length() - 1
  while i < j {
    let tmp = chars[i]
    chars[i] = chars[j]
    chars[j] = tmp
    i = i + 1
    j = j - 1
  }
  String::from_array(chars)
}

///|
/// 单元格引用：列名 + 行号，如 `A1`。
pub fn cell_ref(col : Int32, row : Int32) -> String {
  col_to_name(col) + row.to_string()
}

///|
/// 列名转换的边界测试。
test "col_to_name 边界" {
  assert_eq(col_to_name(0), "A")
  assert_eq(col_to_name(25), "Z")
  assert_eq(col_to_name(26), "AA")
  assert_eq(col_to_name(27), "AB")
  assert_eq(col_to_name(51), "AZ")
  assert_eq(col_to_name(52), "BA")
  assert_eq(col_to_name(701), "ZZ")
  assert_eq(col_to_name(702), "AAA")
}

///|
/// 单元格引用应与 Excel 一致。
test "cell_ref 组合" {
  assert_eq(cell_ref(0, 1), "A1")
  assert_eq(cell_ref(2, 5), "C5")
  assert_eq(cell_ref(26, 100), "AA100")
}
