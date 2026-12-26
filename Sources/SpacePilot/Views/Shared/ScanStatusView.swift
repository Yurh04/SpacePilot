import SwiftUI

struct ScanStatusView: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            if model.showsScanStatus {
                ProgressView(value: model.scanProgress)
                    .frame(width: 120)
                Text(verbatim: L10n.scanStatus(for: model.scanStage))
                    .foregroundStyle(.secondary)
            }
            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(L10n.cancel(), systemImage: "xmark") { model.errorMessage = nil }
                    .labelStyle(.iconOnly)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.bar)
    }
}
