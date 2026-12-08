import SwiftUI
import UIKit

struct FriendInvitationShareSheet: UIViewControllerRepresentable {
    let share: FriendInvitationShare

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [share.text], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
