import SwiftUI
import MessageUI
import CoreGraphics

// MARK: - Main Screen (ContentView)

struct ContentView: View {

    @State private var receipt = ReceiptModel()
    @FocusState private var focusedField: FocusField?

    // UI Presentation State
    @State private var pinLivePreviewAtTop: Bool = false
    @State private var showingFullScreenPreview: Bool = false
    @State private var showingSignatureSheet: Bool = false
    @State private var showingBusinessSettings: Bool = false

    // Mail & Share State
    @State private var preparedAttachment: MailAttachment? = nil
    @State private var showingMailComposer: Bool = false
    @State private var sharedPDFURL: URL? = nil
    @State private var showingShareSheet: Bool = false

    // Alert State
    @State private var alertTitle: String = ""
    @State private var alertMessage: String = ""
    @State private var showingAlert: Bool = false
    @State private var showingSentConfirmation: Bool = false

    private enum FocusField: Hashable {
        case receiptNumber
        case customerName
        case customerEmail
        case serviceAddress
        case serviceTime
        case agencyFee
        case otherPayment
        case notes
        case serviceDescription(UUID)
        case serviceHours(UUID)
        case serviceRate(UUID)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Optional pinned live preview header so user can watch the receipt update while typing
                if pinLivePreviewAtTop {
                    pinnedPreviewBanner
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                Form {
                    clientSection
                    serviceAndPricingSection
                    bookingMetadataSection
                    paymentAndGSTSection
                    notesAndSignatureSection
                    businessDetailsSection
                    livePreviewSection
                    deliveryAndActionsSection
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Cleaning Receipt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        receipt.resetForNewReceipt()
                    } label: {
                        Label("New", systemImage: "arrow.counterclockwise")
                    }
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        withAnimation(.snappy) {
                            pinLivePreviewAtTop.toggle()
                        }
                    } label: {
                        Image(systemName: pinLivePreviewAtTop ? "pin.fill" : "pin")
                    }
                    .accessibilityLabel("Pin Live Preview")

                    Button {
                        showingFullScreenPreview = true
                    } label: {
                        Image(systemName: "doc.viewfinder")
                    }
                    .accessibilityLabel("Full Screen Receipt Preview")
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        focusedField = nil
                    }
                    .fontWeight(.semibold)
                }
            }
            // Error & validation alerts
            .alert(alertTitle, isPresented: $showingAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
            // Post-send confirmation alert
            .alert("Receipt Sent!", isPresented: $showingSentConfirmation) {
                Button("Start New Receipt") {
                    receipt.resetForNewReceipt()
                }
                Button("Keep Current", role: .cancel) {}
            } message: {
                Text("Your receipt has been queued for delivery to \(receipt.trimmedEmail).")
            }
            // Native Apple Mail Composer
            .sheet(isPresented: $showingMailComposer) {
                MailView(
                    recipients: [receipt.trimmedEmail],
                    subject: receipt.emailSubject,
                    body: receipt.sendAsHTML ? receipt.formattedHTMLBody() : receipt.formattedPlainTextBody(),
                    isHTML: receipt.sendAsHTML,
                    attachment: preparedAttachment
                ) { result in
                    handleMailResult(result)
                }
                .ignoresSafeArea()
            }
            // Full-screen zoomable receipt preview
            .sheet(isPresented: $showingFullScreenPreview) {
                FullScreenReceiptSheet(receipt: receipt)
            }
            // Dedicated finger-signature capture sheet
            .sheet(isPresented: $showingSignatureSheet) {
                SignatureCaptureSheet(strokes: $receipt.signatureStrokes)
                    .presentationDetents([.medium])
            }
            // Native Share Sheet for saving/sharing the generated PDF
            .sheet(isPresented: $showingShareSheet) {
                if let sharedPDFURL {
                    ActivityShareSheet(items: [sharedPDFURL])
                        .presentationDetents([.medium, .large])
                }
            }
        }
    }

    // MARK: - Pinned Mini Preview Bar

    private var pinnedPreviewBanner: some View {
        VStack(spacing: 6) {
            HStack {
                Label("Live Preview", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ReceiptPalette.navyPrimary)
                Spacer()
                Text("Total: \(ReceiptModel.formatCurrency(receipt.totalPaid))")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(ReceiptPalette.navyPrimary)
                Button {
                    showingFullScreenPreview = true
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.semibold))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            ScaledReceiptPreview(receipt: receipt)
                .frame(maxHeight: 210)
                .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
                .padding(.bottom, 8)
                .onTapGesture {
                    showingFullScreenPreview = true
                }
        }
        .background(Color(.secondarySystemGroupedBackground))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    // MARK: - Form Sections

    private var clientSection: some View {
        Section {
            TextField("Customer Name (Required)", text: $receipt.customerName)
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                .focused($focusedField, equals: .customerName)

            HStack {
                TextField("Customer Email (Required)", text: $receipt.customerEmail)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .customerEmail)

                if !receipt.trimmedEmail.isEmpty {
                    Image(systemName: receipt.isEmailValid ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(receipt.isEmailValid ? .green : .orange)
                        .imageScale(.medium)
                        .accessibilityLabel(receipt.isEmailValid ? "Valid email" : "Invalid email format")
                }
            }

            TextField("Service Address (Optional)", text: $receipt.serviceAddress)
                .textContentType(.fullStreetAddress)
                .textInputAutocapitalization(.words)
                .focused($focusedField, equals: .serviceAddress)
        } header: {
            Text("Client Details")
        } footer: {
            if !receipt.trimmedEmail.isEmpty && !receipt.isEmailValid {
                Text("Enter a valid email address such as client@example.com.")
                    .foregroundStyle(.orange)
            }
        }
    }

    private var serviceAndPricingSection: some View {
        Section {
            Picker("Pricing Mode", selection: $receipt.pricingMode) {
                ForEach(PricingMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            // Quick preset picker for the primary service row
            Picker("Service Type", selection: $receipt.selectedPreset) {
                ForEach(CleaningServicePreset.allCases) { preset in
                    Text(preset.rawValue).tag(preset)
                }
            }
            .onChange(of: receipt.selectedPreset) { _, newPreset in
                guard !receipt.serviceItems.isEmpty else { return }
                if newPreset != .custom {
                    receipt.serviceItems[0].description = newPreset.rawValue
                }
            }

            // Individual service rows
            ForEach($receipt.serviceItems) { $item in
                let itemID = item.id
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        TextField("Service Description", text: $item.description)
                            .fontWeight(.medium)
                            .focused($focusedField, equals: .serviceDescription(itemID))

                        if receipt.serviceItems.count > 1 {
                            Button(role: .destructive) {
                                receipt.serviceItems.removeAll { $0.id == itemID }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if receipt.pricingMode == .hourly {
                        HStack(spacing: 12) {
                            HStack(spacing: 6) {
                                Text("Hours")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                TextField("0", text: $item.hoursText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .focused($focusedField, equals: .serviceHours(itemID))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8))

                            HStack(spacing: 4) {
                                Text("$/hr")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                TextField("0.00", text: $item.rateText)
                                    .keyboardType(.decimalPad)
                                    .multilineTextAlignment(.trailing)
                                    .focused($focusedField, equals: .serviceRate(itemID))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8))
                        }

                        HStack {
                            Text("Line Amount")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(ReceiptModel.formatCurrency(item.amount(for: .hourly)))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(ReceiptPalette.navyPrimary)
                        }
                    } else {
                        HStack {
                            Text("Price / Amount ($)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("$")
                                .foregroundStyle(.secondary)
                            TextField("0.00", text: $item.rateText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 120)
                                .focused($focusedField, equals: .serviceRate(itemID))
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Button {
                receipt.addServiceItem()
            } label: {
                Label("Add Another Service Line", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.medium))
            }

            HStack {
                Text("Agency Fee")
                Spacer()
                Text("$")
                    .foregroundStyle(.secondary)
                TextField("0.00", text: $receipt.agencyFeeText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 110)
                    .focused($focusedField, equals: .agencyFee)
            }

            HStack {
                Text("Client Charge")
                    .fontWeight(.semibold)
                Spacer()
                Text(ReceiptModel.formatCurrency(receipt.clientCharge))
                    .fontWeight(.bold)
                    .foregroundStyle(ReceiptPalette.navyPrimary)
            }
        } header: {
            Text("Services & Rate Breakdown")
        } footer: {
            Text("Client charge = hours × your hourly rate + agency fee")
        }
    }

    private var bookingMetadataSection: some View {
        Section("Dates & Receipt Details") {
            HStack {
                Text("Receipt No.")
                Spacer()
                TextField("REC-001", text: $receipt.receiptNumber)
                    .multilineTextAlignment(.trailing)
                    .focused($focusedField, equals: .receiptNumber)
                Button {
                    receipt.receiptNumber = ReceiptModel.generateReceiptNumber()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Generate New Receipt Number")
            }

            DatePicker(
                "Date Issued",
                selection: $receipt.dateIssued,
                displayedComponents: .date
            )

            DatePicker(
                "Date of Service",
                selection: $receipt.dateOfService,
                displayedComponents: .date
            )

            HStack {
                Text("Time (Start – Finish)")
                Spacer()
                TextField("e.g. 9:00 AM – 12:00 PM", text: $receipt.serviceTimeRange)
                    .multilineTextAlignment(.trailing)
                    .focused($focusedField, equals: .serviceTime)
            }
        }
    }

    private var paymentAndGSTSection: some View {
        Section("Payment Received By & GST") {
            Picker("Payment Method", selection: $receipt.paymentMethod) {
                ForEach(PaymentMethod.allCases) { method in
                    Text(method.rawValue).tag(method)
                }
            }

            if receipt.paymentMethod == .other {
                TextField("Specify Payment Method (e.g. PayID)", text: $receipt.otherPaymentDescription)
                    .focused($focusedField, equals: .otherPayment)
            }

            Picker("GST Treatment", selection: $receipt.gstOption) {
                ForEach(GSTOption.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }

            HStack {
                Text("Total Paid")
                    .font(.headline)
                Spacer()
                Text(ReceiptModel.formatCurrency(receipt.totalPaid))
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(ReceiptPalette.navyPrimary)
            }
        }
    }

    private var notesAndSignatureSection: some View {
        Section("Notes & Client Signature") {
            TextField("Optional Notes (e.g. Thank you!)", text: $receipt.notes, axis: .vertical)
                .lineLimit(1...3)
                .focused($focusedField, equals: .notes)

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Client Signature")
                    Text(receipt.signatureStrokes.isEmpty ? "Optional on-screen signature" : "Signature captured")
                        .font(.caption)
                        .foregroundStyle(receipt.signatureStrokes.isEmpty ? Color.secondary : Color.green)
                }

                Spacer()

                if !receipt.signatureStrokes.isEmpty {
                    Button("Clear", role: .destructive) {
                        receipt.signatureStrokes.removeAll()
                    }
                    .buttonStyle(.borderless)
                    .font(.subheadline)
                    .padding(.trailing, 8)
                }

                Button {
                    focusedField = nil
                    showingSignatureSheet = true
                } label: {
                    Label(receipt.signatureStrokes.isEmpty ? "Sign" : "Edit", systemImage: "signature")
                        .font(.subheadline.weight(.medium))
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var businessDetailsSection: some View {
        Section {
            DisclosureGroup("Business Header Details", isExpanded: $showingBusinessSettings) {
                TextField("Name Line 1", text: $receipt.businessOwnerFirstLine)
                    .textInputAutocapitalization(.characters)
                TextField("Name Line 2", text: $receipt.businessOwnerSecondLine)
                    .textInputAutocapitalization(.characters)
                TextField("Service Subtitle", text: $receipt.businessSubtitle)
                    .textInputAutocapitalization(.characters)
                TextField("ABN", text: $receipt.businessABN)
                    .keyboardType(.numbersAndPunctuation)
            }
        }
    }

    private var livePreviewSection: some View {
        Section {
            VStack(spacing: 10) {
                ScaledReceiptPreview(receipt: receipt)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.black.opacity(0.10), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.08), radius: 6, y: 3)
                    .onTapGesture {
                        showingFullScreenPreview = true
                    }

                Button {
                    showingFullScreenPreview = true
                } label: {
                    Label("Tap to Expand & Zoom Preview", systemImage: "magnifyingglass.circle")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(ReceiptPalette.tealLabel)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 6)
        } header: {
            HStack {
                Text("Live Receipt Preview")
                Spacer()
                Text("Updates Live")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(ReceiptPalette.goldAccent)
            }
        }
    }

    private var deliveryAndActionsSection: some View {
        Section("Email Delivery") {
            Toggle("Attach Official PDF Receipt", isOn: $receipt.attachPDFToEmail)

            Picker("Email Body Format", selection: $receipt.sendAsHTML) {
                Text("Formatted HTML").tag(true)
                Text("Plain Text").tag(false)
            }

            // Primary Action: Send Receipt via Native Mail Composer
            Button {
                handleSendReceiptTapped()
            } label: {
                HStack {
                    Spacer()
                    Label("Send Receipt to Customer", systemImage: "paperplane.fill")
                        .font(.headline)
                    Spacer()
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(ReceiptPalette.navyPrimary)
            .foregroundStyle(.white)

            // Secondary Action: Export / Share PDF (great for Simulator, Files, AirDrop, WhatsApp)
            Button {
                handleExportPDFTapped()
            } label: {
                HStack {
                    Spacer()
                    Label("Share / Save PDF Receipt", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                }
            }
        }
    }

    // MARK: - Actions & Error Handling

    @MainActor
    private func handleSendReceiptTapped() {
        focusedField = nil

        // 1. Validate required customer, email, and service fields
        if let validationError = receipt.validationErrorMessage() {
            alertTitle = "Check Receipt Details"
            alertMessage = validationError
            showingAlert = true
            return
        }

        // 2. Verify Apple Mail availability on the device
        guard MailView.canSendMail else {
            alertTitle = "Mail Account Not Configured"
            alertMessage = "This device does not have an email account configured in the native Apple Mail app. Please add an account in Settings > Mail, or tap “Share / Save PDF Receipt” below."
            showingAlert = true
            return
        }

        // 3. Render crisp vector PDF attachment if enabled
        if receipt.attachPDFToEmail {
            let pdfData = ReceiptPDFRenderer.renderPDF(for: receipt)
            preparedAttachment = MailAttachment(
                data: pdfData,
                mimeType: "application/pdf",
                fileName: receipt.pdfFileName
            )
        } else {
            preparedAttachment = nil
        }

        // 4. Present MFMailComposeViewController
        showingMailComposer = true
    }

    @MainActor
    private func handleExportPDFTapped() {
        focusedField = nil
        let pdfData = ReceiptPDFRenderer.renderPDF(for: receipt)
        let destinationURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(receipt.pdfFileName)

        do {
            try pdfData.write(to: destinationURL, options: .atomic)
            sharedPDFURL = destinationURL
            showingShareSheet = true
        } catch {
            alertTitle = "PDF Export Error"
            alertMessage = "Could not create the PDF receipt file: \(error.localizedDescription)"
            showingAlert = true
        }
    }

    private func handleMailResult(_ result: Result<MFMailComposeResult, Error>) {
        switch result {
        case .success(let mailResult):
            switch mailResult {
            case .sent:
                showingSentConfirmation = true
            case .failed:
                alertTitle = "Email Not Sent"
                alertMessage = "Apple Mail was unable to send the receipt. Please check your connection and try again."
                showingAlert = true
            case .cancelled, .saved:
                break
            @unknown default:
                break
            }
        case .failure(let error):
            alertTitle = "Mail Error"
            alertMessage = error.localizedDescription
            showingAlert = true
        }
    }
}

// MARK: - Exact Brand Palette (Matched to Uploaded Receipt PDF)

enum ReceiptPalette {
    static let headerTealLight = Color(red: 0.106, green: 0.337, blue: 0.400) // #1B5666
    static let headerTealDark  = Color(red: 0.059, green: 0.208, blue: 0.294) // #0F354B
    static let navyPrimary     = Color(red: 0.059, green: 0.208, blue: 0.294) // #0F354B
    static let tealLabel       = Color(red: 0.094, green: 0.298, blue: 0.369) // #184C5E
    static let goldAccent      = Color(red: 0.847, green: 0.624, blue: 0.224) // #D89F39
    static let goldBright      = Color(red: 0.925, green: 0.765, blue: 0.396) // #ECC365
    static let goldCreamFill   = Color(red: 0.988, green: 0.957, blue: 0.882) // #FCF4E1
    static let goldTotalFill   = Color(red: 0.973, green: 0.933, blue: 0.827) // #F8EED3
    static let rowAltFill      = Color(red: 0.949, green: 0.965, blue: 0.973) // #F2F6F8
    static let cardBorder      = Color(red: 0.776, green: 0.831, blue: 0.863) // #C6D4DC
    static let lineRule        = Color(red: 0.620, green: 0.698, blue: 0.741) // #9EB2BD
    static let inkDark         = Color(red: 0.063, green: 0.165, blue: 0.212) // #102A36
    static let inkMuted        = Color(red: 0.373, green: 0.463, blue: 0.510) // #5F7682
    static let footerSubtitle  = Color(red: 0.620, green: 0.714, blue: 0.769) // #9EB6C4
}

// MARK: - Responsive Scaled Container for the Canonical A4 Receipt View

struct ScaledReceiptPreview: View {
    let receipt: ReceiptModel

    private let canonicalWidth: CGFloat = 595

    var body: some View {
        let canonicalHeight = receipt.canonicalDocumentHeight
        GeometryReader { proxy in
            let scale = proxy.size.width / canonicalWidth
            ReceiptDocumentView(receipt: receipt)
                .frame(width: canonicalWidth, height: canonicalHeight)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .clipped()
        }
        .aspectRatio(canonicalWidth / canonicalHeight, contentMode: .fit)
    }
}

// MARK: - Canonical A4 Visual Receipt Template (Matches Provided PDF 1:1)

struct ReceiptDocumentView: View {
    let receipt: ReceiptModel

    var body: some View {
        VStack(spacing: 0) {
            headerBanner
            goldDividerStrip
            receiptBody
            Spacer(minLength: 0)
            footerBanner
        }
        .background(Color.white)
        .environment(\.colorScheme, .light)
    }

    // MARK: 1. Header Banner

    private var headerBanner: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                VStack(alignment: .leading, spacing: -2) {
                    Text(receipt.businessOwnerFirstLine.isEmpty ? "MD SHAIKH" : receipt.businessOwnerFirstLine)
                    Text(receipt.businessOwnerSecondLine.isEmpty ? "SIDDIQUE" : receipt.businessOwnerSecondLine)
                }
                .font(.system(size: 27, weight: .heavy))
                .foregroundStyle(.white)

                Text(receipt.businessSubtitle.isEmpty ? "DOMESTIC CLEANING ASSISTANCE SERVICES" : receipt.businessSubtitle)
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(2.2)
                    .foregroundStyle(ReceiptPalette.goldBright)
                    .padding(.top, 2)

                HStack(spacing: 4) {
                    Text("ABN")
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(.white.opacity(0.88))
                    Text(receipt.businessABN.isEmpty ? "37 289 792 110" : receipt.businessABN)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.white)
                }
                .padding(.top, 2)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(ReceiptPalette.goldBright)

                Text("RECEIPT")
                    .font(.system(size: 20, weight: .heavy))
                    .tracking(3.6)
                    .foregroundStyle(ReceiptPalette.goldBright)
            }
        }
        .padding(.horizontal, 34)
        .padding(.top, 26)
        .padding(.bottom, 22)
        .background(
            LinearGradient(
                colors: [ReceiptPalette.headerTealLight, ReceiptPalette.headerTealDark],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    private var goldDividerStrip: some View {
        Rectangle()
            .fill(ReceiptPalette.goldAccent)
            .frame(height: 9)
    }

    // MARK: 2. Main Receipt Body

    private var receiptBody: some View {
        VStack(alignment: .leading, spacing: 15) {
            // Receipt No. & Date Issued
            HStack(spacing: 22) {
                underlinedField(
                    label: "RECEIPT NO.",
                    value: receipt.receiptNumber
                )
                underlinedField(
                    label: "DATE ISSUED",
                    value: ReceiptModel.formatDate(receipt.dateIssued)
                )
            }

            // CLIENT Section
            VStack(alignment: .leading, spacing: 10) {
                sectionHeading("CLIENT")

                underlinedField(
                    label: "CLIENT NAME",
                    value: receipt.customerName
                )

                underlinedField(
                    label: "SERVICE ADDRESS",
                    value: receipt.serviceAddress
                )

                HStack(spacing: 22) {
                    underlinedField(
                        label: "DATE OF SERVICE",
                        value: ReceiptModel.formatDate(receipt.dateOfService)
                    )
                    underlinedField(
                        label: "TIME (START – FINISH)",
                        value: receipt.serviceTimeRange
                    )
                }
            }

            // SERVICES PROVIDED Table
            VStack(alignment: .leading, spacing: 6) {
                sectionHeading("SERVICES PROVIDED")
                servicesTable
            }

            // RATE BREAKDOWN Cards
            VStack(alignment: .leading, spacing: 6) {
                sectionHeading("RATE BREAKDOWN")
                rateBreakdownRow
                Text("Client charge = hours × your hourly rate + agency fee")
                    .font(.system(size: 8.5, weight: .regular))
                    .foregroundStyle(ReceiptPalette.inkMuted)
            }

            // PAYMENT RECEIVED BY & SUMMARY TOTALS BOX
            HStack(alignment: .top, spacing: 18) {
                paymentCheckboxesColumn
                    .frame(maxWidth: .infinity, alignment: .leading)

                totalsSummaryBox
                    .frame(width: 225)
            }

            // NOTES & CLIENT SIGNATURE
            HStack(alignment: .bottom, spacing: 24) {
                underlinedField(
                    label: "NOTES",
                    value: receipt.notes
                )

                signatureField
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 34)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    // MARK: Services Table

    private var servicesTable: some View {
        let rows = receipt.displayTableRows
        let totalRowCount = max(3, rows.count)

        return VStack(spacing: 0) {
            // Table Header
            HStack(spacing: 0) {
                Text("DESCRIPTION")
                    .tracking(1.1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("HOURS")
                    .tracking(1.1)
                    .frame(width: 65, alignment: .center)
                Text("RATE")
                    .tracking(1.1)
                    .frame(width: 80, alignment: .trailing)
                Text("AMOUNT")
                    .tracking(1.1)
                    .frame(width: 90, alignment: .trailing)
            }
            .font(.system(size: 8.5, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(ReceiptPalette.navyPrimary)

            // Zebra-striped rows (minimum 3 rows to match template appearance)
            ForEach(0..<totalRowCount, id: \.self) { index in
                let isAlternate = index % 2 == 1
                HStack(spacing: 0) {
                    if index < rows.count {
                        let row = rows[index]
                        Text(row.description)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(row.hoursDisplay)
                            .frame(width: 65, alignment: .center)
                        Text(row.rateDisplay)
                            .frame(width: 80, alignment: .trailing)
                        Text(row.amountDisplay)
                            .fontWeight(.semibold)
                            .frame(width: 90, alignment: .trailing)
                    } else {
                        Spacer()
                    }
                }
                .font(.system(size: 10, weight: .regular))
                .foregroundStyle(ReceiptPalette.inkDark)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(isAlternate ? ReceiptPalette.rowAltFill : Color.white)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(ReceiptPalette.cardBorder)
                        .frame(height: 0.75)
                }
            }
        }
    }

    // MARK: Rate Breakdown Cards

    private var rateBreakdownRow: some View {
        HStack(spacing: 12) {
            // Card 1: Your Hourly Rate
            VStack(alignment: .leading, spacing: 6) {
                Text("YOUR HOURLY RATE")
                    .font(.system(size: 7.5, weight: .bold))
                    .tracking(0.9)
                    .foregroundStyle(ReceiptPalette.tealLabel)

                if receipt.pricingMode == .hourly {
                    Text("$ \(ReceiptModel.formatNumberOnly(receipt.primaryHourlyRate)) /hr")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(ReceiptPalette.navyPrimary)
                } else {
                    Text("$ — /hr")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(ReceiptPalette.inkMuted)
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(ReceiptPalette.rowAltFill, in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(ReceiptPalette.cardBorder, lineWidth: 1)
            )

            // Card 2: Agency Fee
            VStack(alignment: .leading, spacing: 6) {
                Text("AGENCY FEE")
                    .font(.system(size: 7.5, weight: .bold))
                    .tracking(0.9)
                    .foregroundStyle(ReceiptPalette.tealLabel)

                Text("$ \(ReceiptModel.formatNumberOnly(receipt.agencyFee))")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(ReceiptPalette.navyPrimary)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(ReceiptPalette.rowAltFill, in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(ReceiptPalette.cardBorder, lineWidth: 1)
            )

            // Card 3: Client Charge (Highlighted in Gold)
            VStack(alignment: .leading, spacing: 6) {
                Text("CLIENT CHARGE")
                    .font(.system(size: 7.5, weight: .bold))
                    .tracking(0.9)
                    .foregroundStyle(ReceiptPalette.inkDark)

                Text("$ \(ReceiptModel.formatNumberOnly(receipt.clientCharge))")
                    .font(.system(size: 12.5, weight: .heavy))
                    .foregroundStyle(ReceiptPalette.navyPrimary)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(ReceiptPalette.goldCreamFill, in: RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(ReceiptPalette.goldAccent, lineWidth: 1.5)
            )
        }
    }

    // MARK: Payment Checkboxes & Totals Box

    private var paymentCheckboxesColumn: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionHeading("PAYMENT RECEIVED BY")

            HStack(spacing: 18) {
                receiptCheckbox(label: "Cash", isChecked: receipt.paymentMethod == .cash)
                    .frame(width: 72, alignment: .leading)
                receiptCheckbox(label: "Bank transfer", isChecked: receipt.paymentMethod == .bankTransfer)
            }

            HStack(spacing: 18) {
                receiptCheckbox(label: "Card", isChecked: receipt.paymentMethod == .card)
                    .frame(width: 72, alignment: .leading)

                HStack(spacing: 4) {
                    receiptCheckbox(label: "Other", isChecked: receipt.paymentMethod == .other)
                    VStack(spacing: 1) {
                        Text(receipt.paymentMethod == .other ? receipt.otherPaymentDescription : "")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(ReceiptPalette.inkDark)
                            .lineLimit(1)
                            .frame(width: 72, height: 12, alignment: .leading)
                        Rectangle()
                            .fill(ReceiptPalette.inkMuted)
                            .frame(width: 72, height: 0.8)
                    }
                }
            }

            HStack(spacing: 16) {
                receiptCheckbox(label: "No GST charged", isChecked: receipt.gstOption.isNoGSTChecked)
                receiptCheckbox(label: "GST included", isChecked: receipt.gstOption.isGSTIncludedChecked)
            }
        }
    }

    private var totalsSummaryBox: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Subtotal")
                    .font(.system(size: 10, weight: .regular))
                Spacer()
                Text(ReceiptModel.formatCurrency(receipt.subtotalAmount))
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(ReceiptPalette.inkDark)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Color.white)

            Rectangle()
                .fill(ReceiptPalette.cardBorder)
                .frame(height: 0.8)

            HStack {
                Text("GST (if any)")
                    .font(.system(size: 10, weight: .regular))
                Spacer()
                Text(ReceiptModel.formatCurrency(receipt.gstAmount))
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(ReceiptPalette.inkDark)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(Color.white)

            Rectangle()
                .fill(ReceiptPalette.goldAccent)
                .frame(height: 2)

            HStack {
                Text("TOTAL PAID")
                    .font(.system(size: 12, weight: .heavy))
                Spacer()
                Text(ReceiptModel.formatCurrency(receipt.totalPaid))
                    .font(.system(size: 12.5, weight: .heavy))
            }
            .foregroundStyle(ReceiptPalette.navyPrimary)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(ReceiptPalette.goldTotalFill)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(ReceiptPalette.navyPrimary, lineWidth: 1.8)
        )
    }

    // MARK: Signature Field

    private var signatureField: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("CLIENT SIGNATURE")
                .font(.system(size: 8.5, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(ReceiptPalette.tealLabel)

            GeometryReader { geo in
                ZStack {
                    ForEach(Array(receipt.signatureStrokes.enumerated()), id: \.offset) { _, stroke in
                        Path { path in
                            guard let first = stroke.first else { return }
                            path.move(to: CGPoint(x: first.x * geo.size.width, y: first.y * geo.size.height))
                            for point in stroke.dropFirst() {
                                path.addLine(to: CGPoint(x: point.x * geo.size.width, y: point.y * geo.size.height))
                            }
                        }
                        .stroke(
                            ReceiptPalette.navyPrimary,
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                        )
                    }
                }
            }
            .frame(height: 22)

            Rectangle()
                .fill(ReceiptPalette.lineRule)
                .frame(height: 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: 3. Footer Banner

    private var footerBanner: some View {
        VStack(spacing: 3) {
            Text("Thank you for trusting me with your home.")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ReceiptPalette.goldBright)

            Text("Keep this receipt for your records.")
                .font(.system(size: 8.5, weight: .regular))
                .foregroundStyle(ReceiptPalette.footerSubtitle)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(ReceiptPalette.navyPrimary)
    }

    // MARK: Reusable Template Subcomponents

    private func sectionHeading(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 9.5, weight: .heavy))
            .tracking(2.0)
            .foregroundStyle(ReceiptPalette.goldAccent)
    }

    private func underlinedField(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 8.5, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(ReceiptPalette.tealLabel)

            Text(value)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(ReceiptPalette.inkDark)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 17, alignment: .leading)

            Rectangle()
                .fill(ReceiptPalette.lineRule)
                .frame(height: 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func receiptCheckbox(label: String, isChecked: Bool) -> some View {
        HStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(isChecked ? ReceiptPalette.tealLabel : Color.white)
                    .frame(width: 12, height: 12)
                    .overlay(
                        RoundedRectangle(cornerRadius: 2.5)
                            .stroke(ReceiptPalette.tealLabel, lineWidth: 1.2)
                    )

                if isChecked {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                }
            }

            Text(label)
                .font(.system(size: 9.5, weight: .regular))
                .foregroundStyle(ReceiptPalette.inkDark)
        }
    }
}

// MARK: - Vector PDF Generator (Native SwiftUI ImageRenderer)

enum ReceiptPDFRenderer {

    /// Renders `ReceiptDocumentView` directly into a crisp vector A4 PDF `Data` payload.
    @MainActor
    static func renderPDF(for receipt: ReceiptModel) -> Data {
        let pageWidth: CGFloat = 595
        let pageHeight: CGFloat = receipt.canonicalDocumentHeight

        let documentView = ReceiptDocumentView(receipt: receipt)
            .frame(width: pageWidth, height: pageHeight)

        let renderer = ImageRenderer(content: documentView)
        let pdfData = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)

        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let pdfContext = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return Data()
        }

        renderer.render { size, renderInContext in
            pdfContext.beginPDFPage(nil)
            let scale = min(pageWidth / max(size.width, 1), pageHeight / max(size.height, 1))
            let xOffset = (pageWidth - size.width * scale) / 2.0
            let yOffset = (pageHeight - size.height * scale) / 2.0

            pdfContext.saveGState()
            pdfContext.translateBy(x: xOffset, y: yOffset)
            pdfContext.scaleBy(x: scale, y: scale)
            renderInContext(pdfContext)
            pdfContext.restoreGState()

            pdfContext.endPDFPage()
            pdfContext.closePDF()
        }

        return pdfData as Data
    }
}

// MARK: - Full-Screen Zoomable Receipt Inspection Sheet

struct FullScreenReceiptSheet: View {
    @Environment(\.dismiss) private var dismiss
    let receipt: ReceiptModel

    @State private var zoomScale: CGFloat = 1.0
    @State private var lastZoomScale: CGFloat = 1.0

    var body: some View {
        NavigationStack {
            ScrollView([.horizontal, .vertical]) {
                ScaledReceiptPreview(receipt: receipt)
                    .frame(width: 360 * zoomScale)
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 5)
                    .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .gesture(
                MagnifyGesture()
                    .onChanged { value in
                        zoomScale = min(max(lastZoomScale * value.magnification, 1.0), 3.0)
                    }
                    .onEnded { _ in
                        lastZoomScale = zoomScale
                    }
            )
            .navigationTitle("Receipt Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if zoomScale > 1.01 {
                        Button("Reset Zoom") {
                            withAnimation {
                                zoomScale = 1.0
                                lastZoomScale = 1.0
                            }
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - Touch Signature Capture Sheet

struct SignatureCaptureSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var strokes: [[CGPoint]]

    @State private var activeStroke: [CGPoint] = []

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text("Ask the client to sign inside the box below using their finger.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                GeometryReader { geo in
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.white)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(ReceiptPalette.cardBorder, lineWidth: 1.5)
                            )

                        // Signature baseline
                        VStack {
                            Spacer()
                            Rectangle()
                                .fill(ReceiptPalette.lineRule.opacity(0.6))
                                .frame(height: 1)
                                .padding(.horizontal, 20)
                                .padding(.bottom, 26)
                        }

                        // Saved + active strokes
                        ForEach(Array((strokes + [activeStroke]).enumerated()), id: \.offset) { _, stroke in
                            Path { path in
                                guard let first = stroke.first else { return }
                                path.move(to: CGPoint(x: first.x * geo.size.width, y: first.y * geo.size.height))
                                for pt in stroke.dropFirst() {
                                    path.addLine(to: CGPoint(x: pt.x * geo.size.width, y: pt.y * geo.size.height))
                                }
                            }
                            .stroke(
                                ReceiptPalette.navyPrimary,
                                style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                            )
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard geo.size.width > 0, geo.size.height > 0 else { return }
                                let normX = min(max(value.location.x / geo.size.width, 0), 1)
                                let normY = min(max(value.location.y / geo.size.height, 0), 1)
                                activeStroke.append(CGPoint(x: normX, y: normY))
                            }
                            .onEnded { _ in
                                if !activeStroke.isEmpty {
                                    strokes.append(activeStroke)
                                    activeStroke.removeAll()
                                }
                            }
                    )
                }
                .frame(height: 160)
                .padding(.horizontal)

                Spacer()
            }
            .padding(.top, 12)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Client Signature")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear", role: .destructive) {
                        strokes.removeAll()
                        activeStroke.removeAll()
                    }
                    .disabled(strokes.isEmpty && activeStroke.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - Native UIActivityViewController Wrapper for Sharing PDF

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview {
    ContentView()
}
