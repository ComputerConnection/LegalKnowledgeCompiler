import SwiftUI
import LKCCore
import LKCIngest

struct IngestionProgressView: View {
    @Environment(OnboardingViewModel.self) private var vm

    var body: some View {
        VStack(spacing: 24) {
            Text("Processing Your Materials")
                .font(.title.bold())

            ProgressView(value: vm.progress.percentComplete, total: 100)
                .progressViewStyle(.linear)
                .frame(maxWidth: 500)

            Text("\(vm.progress.completedFiles) of \(vm.progress.totalFiles) files processed")
                .font(.headline)

            if !vm.progress.currentFile.isEmpty {
                Text("Current: \(vm.progress.currentFile)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            // Live event feed
            ScrollView {
                ProgressFeed(events: vm.progress.events)
            }
            .frame(maxWidth: 600, maxHeight: 300)
            .background(.background.secondary)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding(48)
    }
}
