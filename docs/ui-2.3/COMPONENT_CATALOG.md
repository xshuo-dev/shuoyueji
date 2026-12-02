# Between-Us UI 2.3 — 公共组件目录（COMPONENT_CATALOG）

**分支**：`ui23/premium-redesign`　**基线**：`0f2f4f9`
**依赖**：所有组件均读取 `ShuoTokens`（`lib/shared/design/shuo_tokens.dart`），不内联色值/圆角/间距/字号。

---

## 1. P0 核心组件

### 1.1 ShuoPressable
- **文件**：`lib/shared/design/shuo_pressable.dart`
- **职责**：烁悦纪统一交互件。缩放 + 下沉反馈，**无 Material 涟漪**，48dp 命中区，语义标签。
- **替换目标**：全应用 `InkWell` / `Ink` 的点击场景。
- **关键参数**：`onTap`、`enabled`、`semanticLabel`、`minHeight`（默认 48）、`borderRadius`、`child`。
- **规范**：所有"整行可点/整卡可点"一律用它；不得自建 ripple。

### 1.2 ShuoButton
- **文件**：`lib/shared/design/shuo_button.dart`
- **职责**：品牌按钮，替换 `FilledButton` / `OutlinedButton` / `TextButton`。
- **变体**：`ShuoButtonVariant.primary`（实心玫瑰，标签用奶油色，每屏≤1）/ `secondary`（纸面+腮红描边）/ `ghost`（无填充，玫瑰标签）/ `danger`（危险填充，用于确认删除）。
- **状态**：enabled / pressed / disabled / loading（loading 保持宽度稳定并阻止点击）。
- **关键参数**：`label`、`onPressed`、`variant`、`icon`、`trailingIcon`、`loading`、`expand`、`semanticLabel`、`compact`。
- **规范**：弹窗底部、卡片内联操作、表单提交一律用 `ShuoButton`；标签字号走 `interactiveLabel`（compact 12 / 常规 13）。

### 1.3 ShuoSwitch
- **文件**：`lib/shared/design/shuo_switch.dart`
- **职责**：统一品牌开关视觉，保留状态逻辑。
- **关键参数**：`value`、`onChanged`、`semanticLabel`、`enabled`。
- **规范**：设置页开关一律用 `ShuoSwitch`，替换原生 `Switch`；开关名必须与实际驱动效果对应。

### 1.4 ShuoTextField
- **文件**：`lib/shared/design/shuo_text_field.dart`
- **职责**：统一输入框外观，替换原生 `TextField`/`TextFormField`。
- **关键参数**：`controller`、`initialValue`、`label`、`hintText`、`helperText`、`errorText`、`prefixIcon`、`suffixIcon`、`keyboardType`、`textInputAction`、`maxLines`、`minLines`、`maxLength`、`obscureText`、`enabled`、`autofocus`、`readOnly`、`textCapitalization`、`inputFormatters`、`onChanged`、`onSubmitted`、`onTap`、`focusNode`、`formField`、`validator`、`fieldKey`。
- **规范**：统一外观 + 错误/聚焦/禁用态；表单行为不得退化（保留 validator 与提交回调）。

---

## 2. P1 组件

### 2.1 ShuoTooltip
- **文件**：`lib/shared/design/shuo_tooltip.dart`
- **职责**：统一提示。
- **关键参数**：`message`、`child`、`preferBelow`。

### 2.2 ShuoSegmentedControl
- **文件**：`lib/shared/design/shuo_segmented_control.dart`
- **职责**：品牌分段选择，滑动玫瑰胶囊标记激活段，替换 `SegmentedButton` 与手写 toggle/筛选 chip。
- **关键参数**：`segments`（`List<ShuoSegment<T>>`）、`selected`、`onChanged`、`expand`、`semanticLabel`。
- **ShuoSegment<T>**：`value`、`label`、`icon`、`count`、`semanticLabel`。
- **规范**：模式切换、筛选组（日历/计划笔记）一律用它。

### 2.3 ShuoNavigationBar（品牌化 NavigationBar）
- **文件**：`lib/shared/widgets/shuo_navigation_bar.dart`
- **职责**：品牌化底部导航栏。核心仍用 `NavigationBar` 保留语义/焦点遍历，外层套 house 主题：纸面接缝、玫瑰胶囊指示器、随系统字号缩放的高度。
- **关键参数**：`destinations`（`List<ShuoNavDestination>`）、`selectedIndex`、`onSelected`、`reduceMotion`。
- **ShuoNavDestination**：`label`、`icon`、`selectedIcon`。

### 2.4 ShuoBottomSheet
- **文件**：`lib/shared/design/shuo_bottom_sheet.dart`
- **职责**：品牌底部弹层，纸面/磨砂 + 手柄。
- **关键参数**：`child`、`title`、`padding`、`showHandle`。
- **规范**：替换品牌面底部弹层，过渡统一走 token motion。

---

## 3. P2 组件

### 3.1 ShuoSnackBar
- **文件**：`lib/shared/design/shuo_snack_bar.dart`
- **职责**：纸面轻提示，浮于 Tab 栏之上，替换深色 `SnackBar`。
- **用法**：`ShuoSnackBar.show(context, message: ..., actionLabel: ..., onAction: ..., isError: ...)`；保持原 `ScaffoldMessenger.showSnackBar` 调用点语义。

### 3.2 ShuoEmptyState
- **文件**：`lib/shared/design/shuo_empty_state.dart`
- **职责**：统一空态。
- **关键参数**：`title`、`description`、`icon`、`action`、`compact`。

### 3.3 AppPage（页面骨架）
- **文件**：`lib/shared/widgets/app_page.dart`
- **职责**：统一页面骨架（纸面底、滚动容器、场景背景挂载）。

### 3.4 CircleBadge
- **文件**：`lib/shared/widgets/circle_badge.dart`
- **职责**：圆形徽标/头像底。尺寸走 `tokens.iconXs/Sm/Md/Lg/Xl`，**禁止硬编码 38dp**。

### 3.5 FeatureTile
- **文件**：`lib/shared/widgets/feature_tile.dart`
- **职责**：功能块磁贴，替换 M3 `ListTile` 风格。

### 3.6 SectionHeader
- **文件**：`lib/shared/widgets/section_header.dart`
- **职责**：段头（金线 + 衬线标题）。页面段头统一用它，废除自绘 cream chip / `DialogFieldLabel` 段头。

### 3.7 ShuoInteractiveCard
- **文件**：`lib/shared/design/shuo_interactive_card.dart`
- **职责**：品牌可点卡片（纸面、描边、软阴影、左侧玫瑰强调条、48dp 命中）。
- **关键参数**：`child`、`onTap`、`semanticLabel`、`padding`、`margin`、`radius`、`accent`、`selected`、`enabled`、`minHeight`。

### 3.8 Page 视觉语言（页面骨架）
- **文件**：`lib/shared/widgets/page_visual_language.dart`
- **成员**：`PageSurfaceCard`（统一纸面卡片）、`PageSectionHeader`、`PageListItem`、`PageIconBadge`、`PageInsetPanel` 等。
- **规范**：页面卡片一律用 `PageSurfaceCard` / `ShuoInteractiveCard`，段头用 `PageSectionHeader`，不再自绘三套卡片。

---

## 4. 收敛原则

1. **禁止多套实现**：同一类控件（按钮、开关、输入框、卡片、段头、空态、提示、分段器）只保留上述唯一实现，页面不得再自绘一套。
2. **禁止第二套设计系统**：页面代理不得新建色板/圆角/字号，一律取 `ShuoTokens`。
3. **保留行为**：所有替换必须保留原有业务回调、`Key`、导航与交互行为。
4. **落地状态**：P2 交付前，`ShuoSwitch` / `ShuoTextField` / `ShuoTooltip` / `ShuoSegmentedControl` / `ShuoBottomSheet` / `ShuoSnackBar` / `ShuoEmptyState` 需在页面中实际采用（非仅定义）。
