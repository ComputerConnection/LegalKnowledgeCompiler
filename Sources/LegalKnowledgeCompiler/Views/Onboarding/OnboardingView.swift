import SwiftUI
import LKCCore

struct OnboardingView: View {
    @Environment(DependencyContainer.self) private var container
    @Environment(OnboardingViewModel.self) private var vm
    @State private var currentStep: OnboardingStep = .welcome

    enum OnboardingStep {
        case welcome
        case dropFiles
        case processing
        case courseReview
    }

    var body: some View {
        VStack {
            switch currentStep {
            case .welcome:
                welcomeView
            case .dropFiles:
                dropFilesView
            case .processing:
                IngestionProgressView()
            case .courseReview:
                CourseReviewView {
                    container.isOnboardingComplete = true
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
    }

    private var welcomeView: some View {
        VStack(spacing: 24) {
            Image(systemName: "book.and.wrench")
                .font(.system(size: 64))
                .foregroundStyle(.accent)

            Text("Legal Knowledge Compiler")
                .font(.largeTitle.bold())

            Text("Your personal study intelligence for law school.\nDrop your notes, briefs, and outlines to get started.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 500)

            Button("Get Started") {
                currentStep = .dropFiles
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(48)
    }

    private var dropFilesView: some View {
        VStack(spacing: 24) {
            Text("Import Your Materials")
                .font(.title.bold())

            Text("Drag and drop your files, or click to browse.\nSupported: PDF, DOCX, Markdown, TXT, RTF")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            DropZoneView { urls in
                Task {
                    await vm.startIngestion(files: urls)
                    currentStep = .processing
                }
            }
            .frame(maxWidth: 600, maxHeight: 400)

            HStack {
                Button("Skip for now") {
                    container.isOnboardingComplete = true
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(48)
    }
}
