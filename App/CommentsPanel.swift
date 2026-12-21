import MDiffCore
import SwiftUI

struct CommentsPanel: View {
    let model: ReviewModel
    var body: some View {
        Text("\(model.annotations.count) comments").foregroundStyle(.secondary)
    }
}
