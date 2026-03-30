import SwiftUI
import LKCCore

struct CourseReviewView: View {
    @Environment(OnboardingViewModel.self) private var vm
    let onComplete: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Text("Review Detected Courses")
                .font(.title.bold())

            Text("We detected these courses from your materials.\nConfirm or adjust before continuing.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            List {
                ForEach(vm.detectedCourses, id: \.name) { course in
                    HStack {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 12, height: 12)

                        VStack(alignment: .leading) {
                            Text(course.name)
                                .font(.headline)
                            Text("\(course.documentIds.count) documents")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Text(String(format: "%.0f%%", course.confidence * 100))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .frame(maxWidth: 500, maxHeight: 300)

            HStack(spacing: 16) {
                Button("Edit Courses") {
                    // TODO: Allow manual course editing
                }
                .buttonStyle(.bordered)

                Button("Looks Good") {
                    onComplete()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(48)
    }
}
