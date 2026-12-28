import Combine
import Foundation
import SwiftUI

final class UserState: ObservableObject {
  var userConfig: UserConfig!
  private var configObservation: AnyCancellable?

  @Published var display: String?
  @Published var isShowingRefreshState: Bool
  @Published var navigationPath: [Group] = []
  @Published var sourceAppID: String?

  var keyPath: [String] { navigationPath.compactMap(\.key) }

  var currentGroup: Group? {
    return navigationPath.last
  }

  init(
    userConfig: UserConfig!,
    lastChar: String? = nil,
    isShowingRefreshState: Bool = false
  ) {
    self.userConfig = userConfig
    display = lastChar
    self.isShowingRefreshState = isShowingRefreshState
    self.navigationPath = []
    configObservation = userConfig.$root.dropFirst().sink { [weak self] _ in
      // Navigation contains value copies; a replaced config must never execute stale actions.
      self?.clear()
    }
  }

  func clear() {
    display = nil
    navigationPath = []
    isShowingRefreshState = false
  }

  func navigateToGroup(_ group: Group) {
    navigationPath.append(group)
  }

  func goBack() {
    guard !navigationPath.isEmpty else { return }
    navigationPath.removeLast()
    display = currentGroup?.key
    isShowingRefreshState = false
  }

  /// Global group shortcuts always resolve from the root, even inside another group.
  @discardableResult
  func openRootGroup(for key: String) -> Bool {
    guard
      let group = userConfig.root.actions.compactMap({ item -> Group? in
        guard case .group(let group) = item,
          KeyMaps.glyph(for: group.key ?? "") == KeyMaps.glyph(for: key)
        else { return nil }
        return group
      }).first
    else { return false }

    isShowingRefreshState = false
    display = group.key
    navigationPath = [group]
    return true
  }

  /// Opens the group at `path`, given as indices from the root.
  @discardableResult
  func open(path: [Int]) -> Bool {
    var groups: [Group] = []
    var actions = userConfig.root.actions
    for index in path {
      guard actions.indices.contains(index), case .group(let group) = actions[index] else {
        return false
      }
      groups.append(group)
      actions = group.actions
    }
    guard let last = groups.last else { return false }
    isShowingRefreshState = false
    display = last.key
    navigationPath = groups
    return true
  }
}
