import Foundation
import Observation
import CoreGraphics

// MARK: - Supporting Enums & Line Item Model

/// Controls whether pricing is calculated via hourly breakdown (matching the PDF formula) or a flat fee.
enum PricingMode: String, CaseIterable, Identifiable {
    case hourly = "Hourly Rate"
    case flat = "Flat Price"

    var id: String { rawValue }
}

/// Payment methods matching the checkboxes under "PAYMENT RECEIVED BY" on the receipt template.
enum PaymentMethod: String, CaseIterable, Identifiable {
    case cash = "Cash"
    case bankTransfer = "Bank transfer"
    case card = "Card"
    case other = "Other"

    var id: String { rawValue }
}

/// GST options matching the checkboxes on the Australian ABN receipt template.
enum GSTOption: String, CaseIterable, Identifiable {
    case noGST = "No GST charged"
    case gstIncluded = "GST included (10%)"
    case gstAdded = "Add 10% GST"

    var id: String { rawValue }

    /// Whether the "No GST charged" checkbox on the receipt is checked.
    var isNoGSTChecked: Bool {
        self == .noGST
    }

    /// Whether the "GST included" checkbox on the receipt is checked.
    var isGSTIncludedChecked: Bool {
        self == .gstIncluded || self == .gstAdded
    }
}

/// Common domestic cleaning service presets for fast one-tap selection.
enum CleaningServicePreset: String, CaseIterable, Identifiable {
    case regularCleaning = "Regular Domestic Cleaning"
    case deepCleaning = "Deep / Spring Cleaning"
    case endOfLease = "End of Lease Cleaning"
    case kitchenBathroom = "Kitchen & Bathroom Cleaning"
    case windowOven = "Window & Oven Cleaning"
    case custom = "Custom Service"

    var id: String { rawValue }
}

/// Represents an individual row in the "SERVICES PROVIDED" table.
struct ServiceLineItem: Identifiable, Equatable {
    let id: UUID
    var description: String
    var hoursText: String
    var rateText: String

    init(
        id: UUID = UUID(),
        description: String = CleaningServicePreset.regularCleaning.rawValue,
        hoursText: String = "3",
        rateText: String = "35.00"
    ) {
        self.id = id
        self.description = description
        self.hoursText = hoursText
        self.rateText = rateText
    }

    var hours: Double {
        ReceiptModel.parseDecimal(hoursText)
    }

    var rate: Double {
        ReceiptModel.parseDecimal(rateText)
    }

    /// Computes line amount depending on pricing mode.
    func amount(for mode: PricingMode) -> Double {
        switch mode {
        case .hourly:
            return max(0, hours * rate)
        case .flat:
            return max(0, rate)
        }
    }
}

// MARK: - Main Observable Receipt Model (iOS 17+)

@Observable
final class ReceiptModel {

    // MARK: Business Header Defaults (Matching Provided Template)
    var businessOwnerFirstLine: String = "MD SHAIKH"
    var businessOwnerSecondLine: String = "SIDDIQUE"
    var businessSubtitle: String = "DOMESTIC CLEANING ASSISTANCE SERVICES"
    var businessABN: String = "37 289 792 110"

    // MARK: Receipt Metadata
    var receiptNumber: String = ReceiptModel.generateReceiptNumber()
    var dateIssued: Date = .now

    // MARK: Client & Booking Details
    var customerName: String = ""
    var customerEmail: String = ""
    var serviceAddress: String = ""
    var dateOfService: Date = .now
    var serviceTimeRange: String = ""

    // MARK: Services & Pricing
    var pricingMode: PricingMode = .hourly
    var selectedPreset: CleaningServicePreset = .regularCleaning
    var serviceItems: [ServiceLineItem] = [
        ServiceLineItem(
            description: CleaningServicePreset.regularCleaning.rawValue,
            hoursText: "3",
            rateText: "35.00"
        )
    ]
    var agencyFeeText: String = "0.00"

    // MARK: Payment, GST, Notes & Signature
    var paymentMethod: PaymentMethod = .bankTransfer
    var otherPaymentDescription: String = ""
    var gstOption: GSTOption = .noGST
    var notes: String = ""
    var signatureStrokes: [[CGPoint]] = []

    // MARK: Email Delivery Preferences
    var attachPDFToEmail: Bool = true
    var sendAsHTML: Bool = true

    // MARK: - Computed Business & Service Summaries

    /// Full single-line business name used in the email subject line.
    var fullBusinessName: String {
        let combined = "\(businessOwnerFirstLine) \(businessOwnerSecondLine)"
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !combined.isEmpty else { return "Domestic Cleaning Services" }
        return combined
            .split(separator: " ")
            .map { word in
                word.uppercased() == "MD" ? "MD" : String(word).localizedCapitalized
            }
            .joined(separator: " ")
    }

    /// Primary service title used in the email subject line.
    var primaryServiceSummary: String {
        let nonEmpty = serviceItems
            .map { $0.description.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard let first = nonEmpty.first else {
            return "Cleaning Service"
        }
        if nonEmpty.count == 1 {
            return first
        }
        return "\(first) + \(nonEmpty.count - 1) more"
    }

    /// Pre-filled email subject: "Receipt for [Service Provided] - [Business Name]"
    var emailSubject: String {
        "Receipt for \(primaryServiceSummary) - \(fullBusinessName)"
    }

    /// Suggested PDF filename without illegal path characters.
    var pdfFileName: String {
        let sanitized = receiptNumber
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: " ", with: "_")
        let code = sanitized.isEmpty ? "Receipt" : sanitized
        return "Receipt-\(code).pdf"
    }

    // MARK: - Financial Calculations
    // Formula on template: Client charge = hours × your hourly rate + agency fee

    var totalHours: Double {
        guard pricingMode == .hourly else { return 0 }
        return serviceItems.reduce(0) { $0 + max(0, $1.hours) }
    }

    /// Displays the primary hourly rate in the "YOUR HOURLY RATE" card.
    var primaryHourlyRate: Double {
        guard pricingMode == .hourly else { return 0 }
        return serviceItems.first?.rate ?? 0
    }

    var agencyFee: Double {
        max(0, Self.parseDecimal(agencyFeeText))
    }

    var servicesTotal: Double {
        serviceItems.reduce(0) { $0 + $1.amount(for: pricingMode) }
    }

    /// Client charge = sum(hours × hourly rate) + agency fee
    var clientCharge: Double {
        servicesTotal + agencyFee
    }

    /// Subtotal before or excluding GST depending on selected GST mode.
    var subtotalAmount: Double {
        switch gstOption {
        case .noGST, .gstAdded:
            return clientCharge
        case .gstIncluded:
            // Australian GST-inclusive pricing: GST is 1/11th of the GST-inclusive total.
            return clientCharge - gstAmount
        }
    }

    /// Australian 10% GST calculation.
    var gstAmount: Double {
        switch gstOption {
        case .noGST:
            return 0
        case .gstIncluded:
            return clientCharge / 11.0
        case .gstAdded:
            return clientCharge * 0.10
        }
    }

    /// Final Total Paid shown at the bottom of the summary box.
    var totalPaid: Double {
        switch gstOption {
        case .noGST, .gstIncluded:
            return clientCharge
        case .gstAdded:
            return clientCharge + gstAmount
        }
    }

    /// Canonical A4 height (expands smoothly if more than 3 service rows are added).
    var canonicalDocumentHeight: CGFloat {
        let extraRows = max(0, displayTableRows.count - 3)
        return 842 + CGFloat(extraRows) * 24
    }

    /// Rows rendered inside the "SERVICES PROVIDED" table (includes Agency Fee line if applicable).
    struct DisplayRow: Identifiable {
        let id = UUID()
        let description: String
        let hoursDisplay: String
        let rateDisplay: String
        let amountDisplay: String
    }

    var displayTableRows: [DisplayRow] {
        var rows: [DisplayRow] = serviceItems.compactMap { item in
            let trimmedDesc = item.description.trimmingCharacters(in: .whitespacesAndNewlines)
            let amount = item.amount(for: pricingMode)
            if trimmedDesc.isEmpty && amount == 0 {
                return nil
            }
            let desc = trimmedDesc.isEmpty ? "Cleaning Service" : trimmedDesc
            switch pricingMode {
            case .hourly:
                return DisplayRow(
                    description: desc,
                    hoursDisplay: Self.formatHours(item.hours),
                    rateDisplay: Self.formatCurrency(item.rate),
                    amountDisplay: Self.formatCurrency(amount)
                )
            case .flat:
                return DisplayRow(
                    description: desc,
                    hoursDisplay: "—",
                    rateDisplay: Self.formatCurrency(item.rate),
                    amountDisplay: Self.formatCurrency(amount)
                )
            }
        }

        if agencyFee > 0 {
            rows.append(
                DisplayRow(
                    description: "Agency Fee",
                    hoursDisplay: "—",
                    rateDisplay: "—",
                    amountDisplay: Self.formatCurrency(agencyFee)
                )
            )
        }

        return rows
    }

    // MARK: - Validation

    var trimmedEmail: String {
        customerEmail.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isEmailValid: Bool {
        Self.validateEmail(trimmedEmail)
    }

    /// Validates user inputs prior to opening the mail composer, returning a user-friendly message on failure.
    func validationErrorMessage() -> String? {
        if customerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Please enter the customer's name before sending the receipt."
        }
        if trimmedEmail.isEmpty {
            return "Please enter the customer's email address."
        }
        if !isEmailValid {
            return "“\(trimmedEmail)” doesn't look like a valid email address. Please check the format (e.g. name@example.com)."
        }
        let hasValidService = serviceItems.contains {
            !$0.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if !hasValidService {
            return "Please enter at least one service description."
        }
        if totalPaid <= 0 {
            return "Please enter a valid price or hourly rate greater than $0.00."
        }
        return nil
    }

    static func validateEmail(_ email: String) -> Bool {
        guard !email.isEmpty else { return false }
        let pattern = #"^[A-Z0-9a-z._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,64}$"#
        return email.range(of: pattern, options: .regularExpression) != nil
    }

    // MARK: - Mutating Helpers

    func addServiceItem() {
        serviceItems.append(
            ServiceLineItem(
                description: "",
                hoursText: pricingMode == .hourly ? "1" : "0",
                rateText: pricingMode == .hourly ? String(format: "%.2f", primaryHourlyRate) : "0.00"
            )
        )
    }

    func removeServiceItems(at offsets: IndexSet) {
        guard serviceItems.count > 1 else { return }
        serviceItems.remove(atOffsets: offsets)
    }

    func resetForNewReceipt() {
        receiptNumber = Self.generateReceiptNumber()
        dateIssued = .now
        customerName = ""
        customerEmail = ""
        serviceAddress = ""
        dateOfService = .now
        serviceTimeRange = ""
        selectedPreset = .regularCleaning
        serviceItems = [
            ServiceLineItem(
                description: CleaningServicePreset.regularCleaning.rawValue,
                hoursText: "3",
                rateText: "35.00"
            )
        ]
        agencyFeeText = "0.00"
        notes = ""
        signatureStrokes = []
    }

    // MARK: - Formatting Utilities

    static func parseDecimal(_ text: String) -> Double {
        let cleaned = text
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(cleaned) ?? 0
    }

    private static let currencyFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencySymbol = "$"
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd MMM yyyy"
        return formatter
    }()

    static func formatCurrency(_ amount: Double) -> String {
        currencyFormatter.string(from: NSNumber(value: amount)) ?? String(format: "$%.2f", amount)
    }

    static func formatNumberOnly(_ amount: Double) -> String {
        String(format: "%.2f", amount)
    }

    static func formatHours(_ hours: Double) -> String {
        if hours.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", hours)
        }
        return String(format: "%.2g", hours)
    }

    static func formatDate(_ date: Date) -> String {
        dateFormatter.string(from: date)
    }

    static func generateReceiptNumber() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        let datePart = formatter.string(from: .now)
        let suffix = Int.random(in: 100...999)
        return "REC-\(datePart)-\(suffix)"
    }

    // MARK: - Plain-Text Email Body Generator (Exact Template Structure)

    func formattedPlainTextBody() -> String {
        let clientDisplay = customerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "—"
            : customerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let addressDisplay = serviceAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "—"
            : serviceAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let timeDisplay = serviceTimeRange.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "—"
            : serviceTimeRange.trimmingCharacters(in: .whitespacesAndNewlines)
        let notesDisplay = notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "—"
            : notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let receiptNoDisplay = receiptNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "—"
            : receiptNumber.trimmingCharacters(in: .whitespacesAndNewlines)

        let serviceLines: String = {
            if displayTableRows.isEmpty {
                return "  • Cleaning Service"
            }
            return displayTableRows.map { row in
                if pricingMode == .hourly && row.hoursDisplay != "—" {
                    return "  • \(row.description) — \(row.hoursDisplay) hrs @ \(row.rateDisplay)/hr = \(row.amountDisplay)"
                } else {
                    return "  • \(row.description) — \(row.amountDisplay)"
                }
            }.joined(separator: "\n")
        }()

        let hourlyDisplay = pricingMode == .hourly
            ? "\(Self.formatCurrency(primaryHourlyRate)) /hr"
            : "N/A (Flat Rate)"

        func box(_ checked: Bool) -> String { checked ? "[✓]" : "[ ]" }
        let otherDetail = (paymentMethod == .other && !otherPaymentDescription.isEmpty)
            ? " (\(otherPaymentDescription))"
            : ""

        return """
        ====================================================
        \(businessOwnerFirstLine) \(businessOwnerSecondLine)
        \(businessSubtitle)
        ABN \(businessABN)
        ✨ RECEIPT
        ====================================================

        RECEIPT NO.:   \(receiptNoDisplay)
        DATE ISSUED:   \(Self.formatDate(dateIssued))

        CLIENT
        ----------------------------------------------------
        CLIENT NAME:           \(clientDisplay)
        SERVICE ADDRESS:       \(addressDisplay)
        DATE OF SERVICE:       \(Self.formatDate(dateOfService))
        TIME (START – FINISH): \(timeDisplay)

        SERVICES PROVIDED
        ----------------------------------------------------
        \(serviceLines)

        RATE BREAKDOWN
        ----------------------------------------------------
        YOUR HOURLY RATE:  \(hourlyDisplay)
        AGENCY FEE:        \(Self.formatCurrency(agencyFee))
        CLIENT CHARGE:     \(Self.formatCurrency(clientCharge))
        (Client charge = hours × your hourly rate + agency fee)

        PAYMENT RECEIVED BY
        ----------------------------------------------------
        \(box(paymentMethod == .cash)) Cash          \(box(paymentMethod == .bankTransfer)) Bank transfer
        \(box(paymentMethod == .card)) Card          \(box(paymentMethod == .other)) Other\(otherDetail)
        \(box(gstOption.isNoGSTChecked)) No GST charged  \(box(gstOption.isGSTIncludedChecked)) GST included

        SUMMARY
        ----------------------------------------------------
        Subtotal:      \(Self.formatCurrency(subtotalAmount))
        GST (if any):  \(Self.formatCurrency(gstAmount))
        TOTAL PAID:    \(Self.formatCurrency(totalPaid))

        NOTES: \(notesDisplay)

        ====================================================
        Thank you for trusting me with your home.
        Keep this receipt for your records.
        ====================================================
        """
    }

    // MARK: - Rich HTML Email Body Generator (Exact Visual Match to PDF Template)

    func formattedHTMLBody() -> String {
        func esc(_ text: String) -> String {
            text
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
        }

        let receiptNoDisplay = esc(receiptNumber.isEmpty ? "—" : receiptNumber)
        let dateIssuedDisplay = esc(Self.formatDate(dateIssued))
        let clientDisplay = esc(customerName.isEmpty ? "—" : customerName)
        let addressDisplay = esc(serviceAddress.isEmpty ? "—" : serviceAddress)
        let serviceDateDisplay = esc(Self.formatDate(dateOfService))
        let timeDisplay = esc(serviceTimeRange.isEmpty ? "—" : serviceTimeRange)
        let notesDisplay = esc(notes.isEmpty ? "—" : notes)

        // Render at least 3 rows to mirror the zebra-striped PDF table
        let rowCount = max(3, displayTableRows.count)
        var rowsHTML = ""
        for index in 0..<rowCount {
            let bg = index % 2 == 1 ? "#F2F6F8" : "#FFFFFF"
            if index < displayTableRows.count {
                let row = displayTableRows[index]
                rowsHTML += """
                <tr style="background-color:\(bg);">
                  <td style="padding:8px 10px;border-bottom:1px solid #CBD8DF;color:#102A36;font-size:13px;">\(esc(row.description))</td>
                  <td style="padding:8px 10px;border-bottom:1px solid #CBD8DF;color:#102A36;font-size:13px;text-align:center;">\(esc(row.hoursDisplay))</td>
                  <td style="padding:8px 10px;border-bottom:1px solid #CBD8DF;color:#102A36;font-size:13px;text-align:right;">\(esc(row.rateDisplay))</td>
                  <td style="padding:8px 10px;border-bottom:1px solid #CBD8DF;color:#102A36;font-size:13px;font-weight:600;text-align:right;">\(esc(row.amountDisplay))</td>
                </tr>
                """
            } else {
                rowsHTML += """
                <tr style="background-color:\(bg);">
                  <td style="padding:11px 10px;border-bottom:1px solid #CBD8DF;">&nbsp;</td>
                  <td style="padding:11px 10px;border-bottom:1px solid #CBD8DF;">&nbsp;</td>
                  <td style="padding:11px 10px;border-bottom:1px solid #CBD8DF;">&nbsp;</td>
                  <td style="padding:11px 10px;border-bottom:1px solid #CBD8DF;">&nbsp;</td>
                </tr>
                """
            }
        }

        let hourlyCardValue = pricingMode == .hourly
            ? "\(esc(Self.formatCurrency(primaryHourlyRate))) /hr"
            : "— /hr"

        func checkIcon(_ checked: Bool) -> String {
            if checked {
                return #"<span style="display:inline-block;width:14px;height:14px;line-height:14px;text-align:center;background:#184C5E;color:#FFFFFF;border:1.5px solid #184C5E;border-radius:3px;font-size:10px;font-weight:bold;margin-right:5px;">✓</span>"#
            } else {
                return #"<span style="display:inline-block;width:14px;height:14px;line-height:14px;background:#FFFFFF;border:1.5px solid #184C5E;border-radius:3px;margin-right:5px;">&nbsp;</span>"#
            }
        }

        let otherSuffix = (paymentMethod == .other && !otherPaymentDescription.isEmpty)
            ? ": <u>\(esc(otherPaymentDescription))</u>"
            : " ________"

        return """
        <!DOCTYPE html>
        <html>
        <body style="margin:0;padding:16px;background-color:#EEF3F6;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;">
          <div style="max-width:640px;margin:0 auto;background:#FFFFFF;border-radius:8px;overflow:hidden;box-shadow:0 2px 10px rgba(15,53,75,0.12);">

            <!-- Header -->
            <div style="background:linear-gradient(135deg,#1B5666 0%,#0F354B 100%);background-color:#154656;padding:28px 30px 22px 30px;color:#FFFFFF;">
              <table width="100%" cellpadding="0" cellspacing="0" border="0">
                <tr>
                  <td valign="top">
                    <div style="font-size:24px;font-weight:800;line-height:1.12;letter-spacing:0.5px;color:#FFFFFF;">
                      \(esc(businessOwnerFirstLine))<br>\(esc(businessOwnerSecondLine))
                    </div>
                    <div style="margin-top:8px;font-size:11px;font-weight:700;letter-spacing:2px;color:#ECC365;">
                      \(esc(businessSubtitle))
                    </div>
                    <div style="margin-top:6px;font-size:12px;color:#E2EEF3;">
                      ABN <strong style="color:#FFFFFF;">\(esc(businessABN))</strong>
                    </div>
                  </td>
                  <td valign="top" align="right" style="text-align:right;">
                    <div style="font-size:28px;line-height:1;color:#ECC365;">✨</div>
                    <div style="margin-top:6px;font-size:20px;font-weight:800;letter-spacing:3.5px;color:#ECC365;">RECEIPT</div>
                  </td>
                </tr>
              </table>
            </div>
            <div style="height:8px;background-color:#D89F39;"></div>

            <!-- Body -->
            <div style="padding:24px 30px;">
              <!-- Receipt No & Date Issued -->
              <table width="100%" cellpadding="0" cellspacing="0" border="0" style="margin-bottom:18px;">
                <tr>
                  <td width="48%" valign="top">
                    <div style="font-size:10px;font-weight:700;letter-spacing:1.2px;color:#184C5E;">RECEIPT NO.</div>
                    <div style="padding:6px 0 4px 0;border-bottom:1px solid #9EB2BD;font-size:13px;font-weight:600;color:#102A36;">\(receiptNoDisplay)</div>
                  </td>
                  <td width="4%">&nbsp;</td>
                  <td width="48%" valign="top">
                    <div style="font-size:10px;font-weight:700;letter-spacing:1.2px;color:#184C5E;">DATE ISSUED</div>
                    <div style="padding:6px 0 4px 0;border-bottom:1px solid #9EB2BD;font-size:13px;font-weight:600;color:#102A36;">\(dateIssuedDisplay)</div>
                  </td>
                </tr>
              </table>

              <!-- Client Section -->
              <div style="font-size:11px;font-weight:800;letter-spacing:2px;color:#D89F39;margin-bottom:10px;">CLIENT</div>

              <div style="margin-bottom:12px;">
                <div style="font-size:10px;font-weight:700;letter-spacing:1.2px;color:#184C5E;">CLIENT NAME</div>
                <div style="padding:6px 0 4px 0;border-bottom:1px solid #9EB2BD;font-size:13px;font-weight:600;color:#102A36;">\(clientDisplay)</div>
              </div>

              <div style="margin-bottom:12px;">
                <div style="font-size:10px;font-weight:700;letter-spacing:1.2px;color:#184C5E;">SERVICE ADDRESS</div>
                <div style="padding:6px 0 4px 0;border-bottom:1px solid #9EB2BD;font-size:13px;color:#102A36;">\(addressDisplay)</div>
              </div>

              <table width="100%" cellpadding="0" cellspacing="0" border="0" style="margin-bottom:20px;">
                <tr>
                  <td width="48%" valign="top">
                    <div style="font-size:10px;font-weight:700;letter-spacing:1.2px;color:#184C5E;">DATE OF SERVICE</div>
                    <div style="padding:6px 0 4px 0;border-bottom:1px solid #9EB2BD;font-size:13px;color:#102A36;">\(serviceDateDisplay)</div>
                  </td>
                  <td width="4%">&nbsp;</td>
                  <td width="48%" valign="top">
                    <div style="font-size:10px;font-weight:700;letter-spacing:1.2px;color:#184C5E;">TIME (START – FINISH)</div>
                    <div style="padding:6px 0 4px 0;border-bottom:1px solid #9EB2BD;font-size:13px;color:#102A36;">\(timeDisplay)</div>
                  </td>
                </tr>
              </table>

              <!-- Services Provided -->
              <div style="font-size:11px;font-weight:800;letter-spacing:2px;color:#D89F39;margin-bottom:8px;">SERVICES PROVIDED</div>
              <table width="100%" cellpadding="0" cellspacing="0" border="0" style="border-collapse:collapse;margin-bottom:20px;">
                <tr style="background-color:#0F354B;color:#FFFFFF;">
                  <th align="left" style="padding:8px 10px;font-size:10px;letter-spacing:1.2px;">DESCRIPTION</th>
                  <th align="center" width="70" style="padding:8px 10px;font-size:10px;letter-spacing:1.2px;">HOURS</th>
                  <th align="right" width="85" style="padding:8px 10px;font-size:10px;letter-spacing:1.2px;">RATE</th>
                  <th align="right" width="95" style="padding:8px 10px;font-size:10px;letter-spacing:1.2px;">AMOUNT</th>
                </tr>
                \(rowsHTML)
              </table>

              <!-- Rate Breakdown -->
              <div style="font-size:11px;font-weight:800;letter-spacing:2px;color:#D89F39;margin-bottom:8px;">RATE BREAKDOWN</div>
              <table width="100%" cellpadding="0" cellspacing="0" border="0">
                <tr>
                  <td width="32%" style="background:#F2F6F8;border:1px solid #C6D4DC;border-radius:8px;padding:10px 12px;">
                    <div style="font-size:9px;font-weight:700;letter-spacing:1px;color:#184C5E;">YOUR HOURLY RATE</div>
                    <div style="margin-top:6px;font-size:14px;font-weight:700;color:#0F354B;">\(hourlyCardValue)</div>
                  </td>
                  <td width="2%">&nbsp;</td>
                  <td width="32%" style="background:#F2F6F8;border:1px solid #C6D4DC;border-radius:8px;padding:10px 12px;">
                    <div style="font-size:9px;font-weight:700;letter-spacing:1px;color:#184C5E;">AGENCY FEE</div>
                    <div style="margin-top:6px;font-size:14px;font-weight:700;color:#0F354B;">\(esc(Self.formatCurrency(agencyFee)))</div>
                  </td>
                  <td width="2%">&nbsp;</td>
                  <td width="32%" style="background:#FDF5E2;border:1.5px solid #D89F39;border-radius:8px;padding:10px 12px;">
                    <div style="font-size:9px;font-weight:700;letter-spacing:1px;color:#102A36;">CLIENT CHARGE</div>
                    <div style="margin-top:6px;font-size:14px;font-weight:800;color:#0F354B;">\(esc(Self.formatCurrency(clientCharge)))</div>
                  </td>
                </tr>
              </table>
              <div style="margin-top:5px;margin-bottom:18px;font-size:11px;color:#5F7682;">
                Client charge = hours &times; your hourly rate + agency fee
              </div>

              <!-- Payment Received By & Summary Totals -->
              <table width="100%" cellpadding="0" cellspacing="0" border="0" style="margin-bottom:20px;">
                <tr>
                  <td width="53%" valign="top">
                    <div style="font-size:11px;font-weight:800;letter-spacing:2px;color:#D89F39;margin-bottom:10px;">PAYMENT RECEIVED BY</div>
                    <div style="font-size:12px;color:#102A36;margin-bottom:8px;">
                      \(checkIcon(paymentMethod == .cash)) Cash &nbsp;&nbsp;&nbsp;
                      \(checkIcon(paymentMethod == .bankTransfer)) Bank transfer
                    </div>
                    <div style="font-size:12px;color:#102A36;margin-bottom:8px;">
                      \(checkIcon(paymentMethod == .card)) Card &nbsp;&nbsp;&nbsp;
                      \(checkIcon(paymentMethod == .other)) Other\(otherSuffix)
                    </div>
                    <div style="font-size:12px;color:#102A36;">
                      \(checkIcon(gstOption.isNoGSTChecked)) No GST charged &nbsp;&nbsp;
                      \(checkIcon(gstOption.isGSTIncludedChecked)) GST included
                    </div>
                  </td>
                  <td width="3%">&nbsp;</td>
                  <td width="44%" valign="top">
                    <table width="100%" cellpadding="0" cellspacing="0" border="0" style="border:2px solid #0F354B;border-radius:8px;overflow:hidden;">
                      <tr>
                        <td style="padding:8px 12px;border-bottom:1px solid #CBD8DF;font-size:12px;color:#102A36;">Subtotal</td>
                        <td align="right" style="padding:8px 12px;border-bottom:1px solid #CBD8DF;font-size:12px;font-weight:600;color:#102A36;">\(esc(Self.formatCurrency(subtotalAmount)))</td>
                      </tr>
                      <tr>
                        <td style="padding:8px 12px;border-bottom:2px solid #D89F39;font-size:12px;color:#102A36;">GST (if any)</td>
                        <td align="right" style="padding:8px 12px;border-bottom:2px solid #D89F39;font-size:12px;font-weight:600;color:#102A36;">\(esc(Self.formatCurrency(gstAmount)))</td>
                      </tr>
                      <tr style="background-color:#F8EED3;">
                        <td style="padding:10px 12px;font-size:14px;font-weight:800;color:#0F354B;">TOTAL PAID</td>
                        <td align="right" style="padding:10px 12px;font-size:15px;font-weight:800;color:#0F354B;">\(esc(Self.formatCurrency(totalPaid)))</td>
                      </tr>
                    </table>
                  </td>
                </tr>
              </table>

              <!-- Notes -->
              <div style="margin-bottom:8px;">
                <div style="font-size:10px;font-weight:700;letter-spacing:1.2px;color:#184C5E;">NOTES</div>
                <div style="padding:6px 0 4px 0;border-bottom:1px solid #9EB2BD;font-size:12px;color:#102A36;">\(notesDisplay)</div>
              </div>
            </div>

            <!-- Footer -->
            <div style="background-color:#0F354B;padding:16px 24px;text-align:center;">
              <div style="font-size:13px;font-weight:600;color:#ECC365;">Thank you for trusting me with your home.</div>
              <div style="margin-top:3px;font-size:11px;color:#9EB6C4;">Keep this receipt for your records.</div>
            </div>

          </div>
        </body>
        </html>
        """
    }
}
