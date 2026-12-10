import SwiftUI

final class LocalBox<T>: ObservableObject {
    @Published var value: T

    init(_ value: T) {
        self.value = value
    }
}
