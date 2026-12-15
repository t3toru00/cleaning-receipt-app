import SwiftUI
import MessageUI

// MARK: - Mail Attachment Value Type

/// Represents an optional file attachment (such as the generated PDF receipt) for outgoing emails.
struct MailAttachment {
    let data: Data
    let mimeType: String
    let fileName: String
}

// MARK: - Native Mail Composer Wrapper (UIViewControllerRepresentable)

/// Wraps UIKit's `MFMailComposeViewController` for SwiftUI presentation.
/// Always verify `MailView.canSendMail` before presenting this view in a `.sheet`.
struct MailView: UIViewControllerRepresentable {

    @Environment(\.dismiss) private var dismiss

    let recipients: [String]
    let subject: String
    let body: String
    let isHTML: Bool
    var attachment: MailAttachment? = nil
    var onComplete: ((Result<MFMailComposeResult, Error>) -> Void)? = nil

    /// Checks whether the user's iOS device has an active account configured in Apple Mail.
    static var canSendMail: Bool {
        MFMailComposeViewController.canSendMail()
    }

    // MARK: Coordinator

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        private let parent: MailView

        init(parent: MailView) {
            self.parent = parent
        }

        func mailComposeController(
            _ controller: MFMailComposeViewController,
            didFinishWith result: MFMailComposeResult,
            error: Error?
        ) {
            defer {
                parent.dismiss()
            }
            if let error {
                parent.onComplete?(.failure(error))
            } else {
                parent.onComplete?(.success(result))
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    // MARK: UIViewController Lifecycle

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let mailComposer = MFMailComposeViewController()
        mailComposer.mailComposeDelegate = context.coordinator
        mailComposer.setToRecipients(recipients)
        mailComposer.setSubject(subject)
        mailComposer.setMessageBody(body, isHTML: isHTML)

        if let attachment, !attachment.data.isEmpty {
            mailComposer.addAttachmentData(
                attachment.data,
                mimeType: attachment.mimeType,
                fileName: attachment.fileName
            )
        }

        return mailComposer
    }

    func updateUIViewController(_ uiViewController: MFMailComposeViewController, context: Context) {
        // Configuration is applied once when the mail sheet is presented.
    }
}
