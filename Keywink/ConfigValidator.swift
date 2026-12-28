import Foundation

struct ValidationError: Identifiable, Equatable {
  let id = UUID()
  let path: [Int]  // Path to the item with the error (indices in the actions array)
  let message: String
  let type: ValidationErrorType

  static func == (lhs: ValidationError, rhs: ValidationError) -> Bool {
    lhs.id == rhs.id
  }
}

enum ValidationErrorType {
  case emptyKey
  case nonSingleCharacterKey
  case duplicateKey
  case invalidValue
}

class ConfigValidator {
  static func validate(group: Group) -> [ValidationError] {
    var errors = [ValidationError]()

    // Validate the root group
    validateGroup(group, path: [], errors: &errors)
    validateGlobalShortcuts(in: group, errors: &errors)

    return errors
  }

  private static func validateGroup(_ group: Group, path: [Int], errors: inout [ValidationError]) {
    // Check if the group key is valid (if not root level)
    if !path.isEmpty {
      validateKey(group.key, at: path, errors: &errors)
    }

    // Check for duplicate keys within this group
    var keysInGroup = [String: Int]()  // key: index

    for (index, item) in group.actions.enumerated() {
      let currentPath = path + [index]

      // Get the key from the item
      let key: String?
      switch item {
      case .action(let action):
        key = action.key
        // Validate the key for actions
        validateKey(key, at: currentPath, errors: &errors)
        validateValue(of: action, at: currentPath, errors: &errors)
      case .group(let subgroup):
        key = subgroup.key
        // Recursively validate subgroups
        validateGroup(subgroup, path: currentPath, errors: &errors)
      // Note: We don't validate the key here because it will be validated in the recursive call
      }

      // Check for duplicates
      if let key = key, !key.isEmpty {
        // Normalize key to glyph representation for consistent comparison
        let normalizedKey = KeyMaps.glyph(for: key) ?? key

        if let existingIndex = keysInGroup[normalizedKey] {
          // Found a duplicate key
          let duplicatePath = path + [existingIndex]
          errors.append(
            ValidationError(
              path: duplicatePath,
              message: "Multiple actions for the same key '\(normalizedKey)'",
              type: .duplicateKey
            ))
          errors.append(
            ValidationError(
              path: currentPath,
              message: "Multiple actions for the same key '\(normalizedKey)'",
              type: .duplicateKey
            ))
        } else {
          keysInGroup[normalizedKey] = index
        }
      }
    }
  }

  /// Global shortcuts are active in every app, so each needs a modifier or a function key and
  /// may be used only once.
  private static func validateGlobalShortcuts(in root: Group, errors: inout [ValidationError]) {
    var seen: [KeySimulator.Shortcut: [Int]] = [:]
    for (path, text) in GlobalShortcuts.configuredTexts(in: root) {
      do {
        let shortcut = try GlobalShortcuts.parse(text)
        if let existing = seen[shortcut] {
          for duplicate in [existing, path] {
            errors.append(
              ValidationError(
                path: duplicate, message: "Multiple items use the global shortcut '\(text)'",
                type: .invalidValue))
          }
        } else {
          seen[shortcut] = path
        }
      } catch {
        let reason = (error as? KeySimulator.ParseError)?.message ?? "Invalid shortcut"
        errors.append(
          ValidationError(
            path: path, message: "Global shortcut '\(text)': \(reason)", type: .invalidValue))
      }
    }
  }

  private static func validateValue(
    of action: Action, at path: [Int], errors: inout [ValidationError]
  ) {
    switch action.type {
    case .shortcut:
      do {
        _ = try KeySimulator.parseSequence(action.value)
      } catch let error as KeySimulator.ParseError {
        errors.append(ValidationError(path: path, message: error.message, type: .invalidValue))
      } catch {
        errors.append(
          ValidationError(path: path, message: "Invalid shortcut", type: .invalidValue))
      }
    case .text:
      if action.value.isEmpty {
        errors.append(
          ValidationError(path: path, message: "Text to type is empty", type: .invalidValue))
      }
    default:
      break
    }
  }

  private static func validateKey(_ key: String?, at path: [Int], errors: inout [ValidationError]) {
    guard let key = key else {
      errors.append(
        ValidationError(
          path: path,
          message: "Key is missing",
          type: .emptyKey
        ))
      return
    }

    if key.isEmpty {
      errors.append(
        ValidationError(
          path: path,
          message: "Key is empty",
          type: .emptyKey
        ))
      return
    }

    // Check if key is valid in our key mapping system
    let entry = KeyMaps.entry(for: key) ?? KeyMaps.entry(forText: key)

    if entry == nil && key.count != 1 {
      errors.append(
        ValidationError(
          path: path,
          message: "Key must be a single character or a valid key name",
          type: .nonSingleCharacterKey
        ))
      return
    }

    // Check if key is reserved (only for non-root level)
    if !path.isEmpty, let entry = entry, entry.isReserved {
      errors.append(
        ValidationError(
          path: path,
          message: "Key '\(key)' is reserved and cannot be bound",
          type: .duplicateKey  // Reusing existing error type
        ))
    }
  }

  // Helper function to find an item at a specific path
  static func findItem(in group: Group, at path: [Int]) -> ActionOrGroup? {
    guard !path.isEmpty else { return .group(group) }

    var currentGroup = group
    var remainingPath = path

    while !remainingPath.isEmpty {
      let index = remainingPath.removeFirst()

      guard index < currentGroup.actions.count else { return nil }

      if remainingPath.isEmpty {
        // We've reached the target item
        return currentGroup.actions[index]
      } else {
        // We need to go deeper
        guard case .group(let subgroup) = currentGroup.actions[index] else {
          // Path points through an action, which can't contain other items
          return nil
        }
        currentGroup = subgroup
      }
    }

    return nil
  }
}
