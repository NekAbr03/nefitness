/// Размеры нижней навигации в одном месте.
///
/// Эти же значения продублированы в `design/tokens.json` и SVG-макетах.
/// Меняйте здесь — и «таблетка» вместе с отдельной кнопкой тренера поменяются
/// во всём приложении.
class NavigationTokens {
  const NavigationTokens._();

  /// Высота основной «таблетки».
  static const double pillHeight = 58;

  /// Радиус скругления таблетки (равен половине высоты).
  static const double pillRadius = 29;

  /// Внутренние отступы таблетки.
  static const double pillPaddingH = 8;
  static const double pillPaddingV = 6;

  /// Круглая кнопка тренера.
  static const double coachDiameter = 58;
  static const double coachIconSize = 26;

  /// Иконки и отступы пунктов меню.
  static const double iconSize = 22;
  static const double itemGap = 8;
  static const double itemRadius = 23;
  static const double itemPaddingH = 11;
  static const double itemSelectedPaddingH = 14;
  static const double itemPaddingV = 12;

  /// Расстояние между таблеткой и кругом тренера.
  static const double gap = 10;

  /// Отступы от краёв экрана.
  static const double sideMargin = 16;
  static const double bottomMargin = 10;

  static const double shadowBlur = 26;
  static const double shadowY = 8;
}
