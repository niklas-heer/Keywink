import Defaults

enum Theme: String, Defaults.Serializable {
  case topEdge
  case mysteryBox
  case mini
  case breadcrumbs
  case forTheHorde
  case cheater
  case skin

  /// The looks Leader Key came with. Mystery Box is its default.
  static let originals: [Theme] = [.mysteryBox, .mini, .breadcrumbs, .forTheHorde, .cheater]

  static func classFor(_ value: Theme) -> MainWindow.Type {
    switch value {
    case .topEdge:
      return TopEdge.Window.self
    case .mysteryBox:
      return MysteryBox.Window.self
    case .mini:
      return Mini.Window.self
    case .breadcrumbs:
      return Breadcrumbs.Window.self
    case .forTheHorde:
      return ForTheHorde.Window.self
    case .cheater:
      return Cheater.Window.self
    case .skin:
      // Someone may have deleted the skin's folder.
      return SkinLibrary.shared.skin(id: Defaults[.skin]) == nil
        ? TopEdge.Window.self : SkinWindow.self
    }
  }

  static func name(_ value: Theme) -> String {
    switch value {
    case .topEdge: return "Key Guide"
    case .mysteryBox: return "Leader Key (Mystery Box)"
    case .mini: return "Mini"
    case .breadcrumbs: return "Breadcrumbs"
    case .forTheHorde: return "For The Horde"
    case .cheater: return "Cheater"
    case .skin: return "Skin"
    }
  }
}
