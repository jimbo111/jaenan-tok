#!/usr/bin/env python3
"""Generate App Store review attachment PDFs for 재난톡."""

import os
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.units import mm
from reportlab.lib.colors import HexColor
from reportlab.platypus import (
    SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle, HRFlowable
)
from reportlab.lib.enums import TA_LEFT, TA_CENTER
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont

# --- Font setup (Korean) ---
FONT_PATHS = [
    "/System/Library/Fonts/AppleSDGothicNeo.ttc",
    "/System/Library/Fonts/Supplemental/AppleGothic.ttf",
]
FONT_NAME = "Helvetica"
for fp in FONT_PATHS:
    if os.path.exists(fp):
        try:
            pdfmetrics.registerFont(TTFont("AppleSD", fp, subfontIndex=0))
            FONT_NAME = "AppleSD"
            break
        except Exception:
            pass

RED = HexColor("#E53935")
DARK = HexColor("#1a1a1a")
GRAY = HexColor("#666666")
LIGHT_BG = HexColor("#f5f5f5")
NOTE_BG = HexColor("#FFF3E0")
BLUE_BG = HexColor("#E3F2FD")
RED_BG = HexColor("#FFEBEE")
GREEN_BG = HexColor("#E8F5E9")
GREEN = HexColor("#2E7D32")

OUT_DIR = os.path.dirname(os.path.abspath(__file__))

def base_styles():
    s = getSampleStyleSheet()
    s.add(ParagraphStyle("KTitle", fontName=FONT_NAME, fontSize=18, leading=24, textColor=RED, spaceAfter=6))
    s.add(ParagraphStyle("KH2", fontName=FONT_NAME, fontSize=13, leading=18, textColor=RED, spaceBefore=14, spaceAfter=4, bold=True))
    s.add(ParagraphStyle("KH3", fontName=FONT_NAME, fontSize=11, leading=15, textColor=DARK, spaceBefore=10, spaceAfter=2, bold=True))
    s.add(ParagraphStyle("KBody", fontName=FONT_NAME, fontSize=10, leading=15, textColor=DARK, spaceAfter=6))
    s.add(ParagraphStyle("KNote", fontName=FONT_NAME, fontSize=9, leading=13, textColor=GRAY, backColor=NOTE_BG, borderPadding=8, spaceBefore=6, spaceAfter=10))
    s.add(ParagraphStyle("KImportant", fontName=FONT_NAME, fontSize=9, leading=13, textColor=DARK, backColor=RED_BG, borderPadding=8, spaceBefore=6, spaceAfter=10))
    s.add(ParagraphStyle("KBlue", fontName=FONT_NAME, fontSize=9, leading=13, textColor=DARK, backColor=BLUE_BG, borderPadding=8, spaceBefore=6, spaceAfter=10))
    s.add(ParagraphStyle("KGreen", fontName=FONT_NAME, fontSize=9, leading=13, textColor=GREEN, backColor=GREEN_BG, borderPadding=8, spaceBefore=10, spaceAfter=10))
    s.add(ParagraphStyle("KFooter", fontName=FONT_NAME, fontSize=8, leading=10, textColor=GRAY, alignment=TA_CENTER))
    s.add(ParagraphStyle("KBullet", fontName=FONT_NAME, fontSize=10, leading=15, textColor=DARK, leftIndent=16, bulletIndent=4))
    return s

def make_table(data, col_widths=None):
    t = Table(data, colWidths=col_widths, hAlign="LEFT")
    t.setStyle(TableStyle([
        ("FONTNAME", (0, 0), (-1, -1), FONT_NAME),
        ("FONTSIZE", (0, 0), (-1, -1), 9),
        ("BACKGROUND", (0, 0), (-1, 0), LIGHT_BG),
        ("GRID", (0, 0), (-1, -1), 0.5, HexColor("#dddddd")),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("TOPPADDING", (0, 0), (-1, -1), 5),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 5),
        ("LEFTPADDING", (0, 0), (-1, -1), 8),
    ]))
    return t

def hr():
    return HRFlowable(width="100%", thickness=0.5, color=HexColor("#dddddd"), spaceBefore=8, spaceAfter=8)

def footer():
    return [Spacer(1, 16), hr(), Paragraph("v1.0.0 | contact@example.com", base_styles()["KFooter"])]

# ============================================================
# PDF 1: Test Instructions
# ============================================================
def build_test_instructions():
    s = base_styles()
    doc = SimpleDocTemplate(os.path.join(OUT_DIR, "test_instructions.pdf"), pagesize=A4,
                            topMargin=25*mm, bottomMargin=20*mm, leftMargin=25*mm, rightMargin=25*mm)
    story = []

    story.append(Paragraph("App Review Test Guide", s["KTitle"]))
    story.append(hr())

    story.append(Paragraph(
        "<b>BLE mesh network app — full testing requires 2+ physical devices.</b><br/>"
        "With 1 device, the app shows 'searching for peers' which is normal.",
        s["KImportant"]))
    story.append(Spacer(1, 8))

    story.append(Paragraph("App Overview", s["KH2"]))
    story.append(Paragraph(
        "Offline emergency messaging via Bluetooth Low Energy mesh networking. "
        "No server, no internet, no login. Built for disaster scenarios "
        "when cellular infrastructure fails.",
        s["KBody"]))

    story.append(Paragraph("1-Device Test", s["KH2"]))
    for item in [
        "Launch -> complete onboarding (intro, nickname, terms consent)",
        "Bluetooth permission screen -> tap '계속' (Continue)",
        "Home screen shows Lobby and Emergency channels",
        "Create a channel via + button",
        "Settings: nickname, relay toggle, legal documents, report export",
    ]:
        story.append(Paragraph(f"&bull; {item}", s["KBullet"]))

    story.append(Paragraph("2-Device Test", s["KH2"]))
    for item in [
        "Launch on both devices, complete onboarding",
        "Tap '계속' -> auto-discovery within 10 seconds",
        "Peers tab shows connected user (nickname, signal strength)",
        "Lobby channel: send/receive messages bidirectionally",
        "Create channel on Device A -> appears on B with 'Join' button",
        "SOS button -> emergency alert + haptic on other device",
    ]:
        story.append(Paragraph(f"&bull; {item}", s["KBullet"]))

    story.append(Paragraph("DM Consent Test (Guideline 1.2)", s["KH2"]))
    for item in [
        "Device A: Peers tab -> tap peer -> 'Send DM' -> send a message",
        "Device B: 'DM Request' appears in channel list with sender's name",
        "Tap the request -> consent dialog shows sender nickname + peer ID",
        "Tap 'Accept' -> chat opens with all messages visible",
        "Or tap 'Decline' -> stays in list as 'Declined', tap again to reconsider",
    ]:
        story.append(Paragraph(f"&bull; {item}", s["KBullet"]))

    story.append(Paragraph("Safety Features Test", s["KH2"]))
    for item in [
        "Long-press message -> report (5 categories) or block sender",
        "Settings -> Safety -> blocked users management",
        "Settings -> Safety -> export report history to clipboard",
        "Send profanity -> automatically masked with ***",
    ]:
        story.append(Paragraph(f"&bull; {item}", s["KBullet"]))

    story.append(Paragraph("Bluetooth Permission Usage", s["KH2"]))
    story.append(make_table([
        ["Permission", "Purpose"],
        ["Bluetooth Always", "Scan for nearby devices and form mesh network"],
        ["BLE Central (Background)", "Receive messages and SOS alerts while backgrounded"],
        ["BLE Peripheral (Background)", "Relay messages to peers beyond direct range"],
        ["Location (Optional)", "Attach GPS coordinates to SOS rescue requests"],
    ], col_widths=[130, 320]))

    story.extend(footer())
    doc.build(story)
    print(f"  -> {os.path.join(OUT_DIR, 'test_instructions.pdf')}")

# ============================================================
# PDF 2: Architecture Overview
# ============================================================
def build_architecture():
    s = base_styles()
    doc = SimpleDocTemplate(os.path.join(OUT_DIR, "architecture_overview.pdf"), pagesize=A4,
                            topMargin=25*mm, bottomMargin=20*mm, leftMargin=25*mm, rightMargin=25*mm)
    story = []

    story.append(Paragraph("Architecture Overview", s["KTitle"]))
    story.append(hr())

    story.append(Paragraph("System Architecture", s["KH2"]))
    story.append(Paragraph(
        "Fully decentralized P2P mesh network over BLE. Each device operates as both "
        "Central (scanner) and Peripheral (advertiser). No server, no internet. "
        "Messages relay through intermediate nodes (TTL=7) to extend range.",
        s["KBody"]))

    story.append(Paragraph("BLE Background Modes", s["KH2"]))
    cell_style = ParagraphStyle("Cell", parent=s["KBody"], fontSize=9, leading=13)
    story.append(make_table([
        ["Mode", "Justification"],
        ["bluetooth-central",
         Paragraph("Scan for peers and receive messages in background. "
         "SOS rescue requests must arrive even when the screen is off.", cell_style)],
        ["bluetooth-peripheral",
         Paragraph("Act as a mesh relay node. Must advertise and send notifications "
         "from background to maintain the network.", cell_style)],
    ], col_widths=[120, 330]))

    story.append(Paragraph("Encryption", s["KH2"]))
    story.append(make_table([
        ["Type", "Algorithm", "Purpose"],
        ["Direct Messages", "Noise Protocol XX\n(X25519 + ChaChaPoly)", "End-to-end 1:1 encryption"],
        ["Channel Messages", "AES-256-GCM\n(PBKDF2 key derivation)", "Password-protected groups"],
        ["Packet Signing", "Ed25519", "Sender auth, tamper prevention"],
    ], col_widths=[100, 145, 200]))

    story.append(Spacer(1, 4))
    story.append(Paragraph(
        "<b>Encryption export:</b> Standard algorithms for personal communication. "
        "ITSAppUsesNonExemptEncryption = YES.",
        s["KBlue"]))

    story.append(Paragraph("Data Handling", s["KH2"]))
    for item in [
        "<b>No server</b> — all data via BLE peer-to-peer only",
        "<b>Local storage</b> — messages in on-device SQLite, never uploaded",
        "<b>Minimal data</b> — only nickname and device-generated peer ID",
        "<b>No tracking</b> — no ad ID, no analytics, no telemetry",
    ]:
        story.append(Paragraph(f"&bull; {item}", s["KBullet"]))

    story.append(Paragraph("Safety & Moderation", s["KH2"]))
    story.append(make_table([
        ["Feature", "Description"],
        ["DM Consent", "Accept/decline before seeing DMs from new peers"],
        ["Blocking", "Block any peer — messages dropped at receive layer"],
        ["Reporting", "5-category report dialog; exportable to developer"],
        ["Content Filter", "Korean profanity auto-filter with evasion detection"],
        ["Rate Limiting", "Per-peer + global relay rate limits (DoS prevention)"],
        ["Zero Tolerance", "EULA clause for CSAM, violence, terrorism"],
        ["24h Response", "Developer reviews exported reports within 24 hours"],
    ], col_widths=[110, 340]))

    story.extend(footer())
    doc.build(story)
    print(f"  -> {os.path.join(OUT_DIR, 'architecture_overview.pdf')}")

# ============================================================
# PDF 3: Guideline Compliance
# ============================================================
def build_compliance():
    s = base_styles()
    doc = SimpleDocTemplate(os.path.join(OUT_DIR, "guideline_compliance.pdf"), pagesize=A4,
                            topMargin=25*mm, bottomMargin=20*mm, leftMargin=25*mm, rightMargin=25*mm)
    story = []

    story.append(Paragraph("App Store Guideline Compliance", s["KTitle"]))
    story.append(hr())

    story.append(Paragraph(
        "How this app complies with Apple's App Store Review Guidelines.",
        s["KBody"]))

    guidelines = [
        ("1.2 User Generated Content", "COMPLIANT",
         "All six UGC requirements met: "
         "(1) DM consent — recipients see sender identity and accept/decline before chat begins. "
         "(2) EULA with zero-tolerance policy for objectionable content (Terms 제4조의2). "
         "(3) Korean profanity auto-filter with evasion detection. "
         "(4) 5-category message reporting (long-press any message). "
         "(5) User blocking — blocked peers' messages dropped at receive layer. "
         "(6) Report export to developer with 24-hour response commitment."),

        ("2.5.1 Bluetooth / BLE Usage", "COMPLIANT",
         "BLE is the core transport, not optional. Background modes (central + peripheral) "
         "required for mesh relay. NSBluetoothAlwaysUsageDescription explains purpose."),

        ("5.1.1 Privacy - Data Collection", "COMPLIANT",
         "Permission screen uses neutral '계속' (Continue) button. No directive language. "
         "PrivacyInfo.xcprivacy included. No data collected or shared."),

        ("5.6 Encryption", "COMPLIANT",
         "ITSAppUsesNonExemptEncryption = YES. Standard algorithms: "
         "Noise XX (X25519 + ChaChaPoly), AES-256-GCM, Ed25519."),

        ("4.0 Minimum Functionality", "COMPLIANT",
         "Unique: offline BLE mesh emergency communication with multi-hop relay, "
         "E2E encryption, SOS with GPS, and mesh networking."),

        ("5.1.2 Privacy Policy", "COMPLIANT",
         "Accessible in-app (Settings > Legal). Describes BLE operation, "
         "local storage, E2E encryption, and relay behavior."),
    ]

    story.append(Spacer(1, 4))
    for section, status, detail in guidelines:
        color = "#2E7D32" if status == "COMPLIANT" else "#757575"
        story.append(Paragraph(
            f"<b>{section}</b> — <font color='{color}'>{status}</font>",
            s["KBody"]))
        story.append(Paragraph(detail, ParagraphStyle("Detail", parent=s["KBody"],
                     fontSize=9, textColor=GRAY, leftIndent=12, spaceBefore=2, spaceAfter=8)))

    story.extend(footer())
    doc.build(story)
    print(f"  -> {os.path.join(OUT_DIR, 'guideline_compliance.pdf')}")

# ============================================================
# PDF 4: Guideline Violation Response
# ============================================================
def build_guideline_response():
    s = base_styles()
    doc = SimpleDocTemplate(os.path.join(OUT_DIR, "guideline_response.pdf"), pagesize=A4,
                            topMargin=25*mm, bottomMargin=20*mm, leftMargin=25*mm, rightMargin=25*mm)
    story = []

    story.append(Paragraph("Guideline Violation Response", s["KTitle"]))
    story.append(hr())

    story.append(Paragraph(
        "App: JaenanTok v1.0.0<br/>"
        "Submission: 6b5a514b-3a1a-44a5-8336-2e6be82e7d63<br/>"
        "Response: March 28, 2026",
        ParagraphStyle("Meta", parent=s["KBody"], fontSize=9, textColor=GRAY, spaceAfter=12)))

    # --- 5.1.1(iv) ---
    story.append(Paragraph("Guideline 5.1.1(iv) — Permission Request", s["KH2"]))
    story.append(Paragraph(
        "<b>Issue:</b> The Bluetooth permission screen used a '권한 허용' (Grant Permission) "
        "button, which directed users to allow the permission.",
        s["KNote"]))
    story.append(Spacer(1, 4))
    story.append(Paragraph(
        "We renamed the button to '계속' (Continue). It now uses neutral language "
        "and simply advances to the next step. The system dialog handles the actual "
        "permission request.",
        s["KBody"]))
    story.append(Paragraph("<b>Resolved.</b> No directive language on the permission screen.", s["KGreen"]))

    # --- 1.2 ---
    story.append(Paragraph("Guideline 1.2 — User Generated Content", s["KH2"]))

    story.append(Paragraph("1. DM Accept/Decline (new)", s["KH3"]))
    story.append(Paragraph(
        "When a user receives a direct message from a new peer, the message "
        "is not immediately visible. A 'DM Request' entry appears in the channel list. "
        "Tapping it opens a consent dialog showing the sender's nickname and peer ID. "
        "The recipient taps 'Accept' to view messages or 'Decline' to dismiss. "
        "Declined requests stay in the list and can be reconsidered at any time.",
        s["KBody"]))
    story.append(Paragraph(
        "<b>Resolved.</b> Recipients see sender identity and must accept before chat begins.",
        s["KGreen"]))

    story.append(Paragraph("2. Zero-Tolerance EULA (updated)", s["KH3"]))
    story.append(Paragraph(
        "Added clause 제4조의2 to the Terms of Service: zero tolerance for CSAM, "
        "direct violence threats, and terrorism content. Same language added to "
        "Community Guidelines (section 2-1). Violations result in immediate blocking "
        "and reporting to authorities.",
        s["KBody"]))
    story.append(Paragraph("<b>Resolved.</b> EULA and Guidelines include explicit zero-tolerance language.", s["KGreen"]))

    story.append(Paragraph("3. Content Filtering, Flagging, Blocking (already present)", s["KH3"]))
    story.append(Paragraph(
        "These were functional in the initial submission: Korean profanity filter "
        "with evasion detection, 5-category report dialog on long-press, and user "
        "blocking that drops messages at the receive layer. We updated the test "
        "guide to demonstrate each feature clearly.",
        s["KBody"]))
    story.append(Paragraph("<b>Already present.</b> Test guide updated for reviewer walkthrough.", s["KGreen"]))

    story.append(Paragraph("4. Developer Response to Reports (new)", s["KH3"]))
    story.append(Paragraph(
        "Since this is a serverless app, reports cannot be sent automatically. "
        "We added a 'Report Export' action in Settings that copies report history "
        "as JSON to the clipboard, with a prompt to email it to the developer. "
        "The Community Guidelines now include a 24-hour response commitment.",
        s["KBody"]))
    story.append(Paragraph(
        "<b>Resolved.</b> Reports exportable to developer. 24-hour review commitment in Guidelines.",
        s["KGreen"]))

    # --- Summary table ---
    story.append(Spacer(1, 8))
    story.append(Paragraph("Summary", s["KH2"]))
    story.append(make_table([
        ["Guideline", "Change"],
        ["5.1.1(iv)", "Permission button: '권한 허용' -> '계속'"],
        ["1.2 — DM consent", "New accept/decline flow for incoming DMs"],
        ["1.2 — EULA", "Zero-tolerance clause for CSAM, violence, terrorism"],
        ["1.2 — Reports", "Export to developer + 24-hour response commitment"],
    ], col_widths=[110, 340]))

    story.extend(footer())
    doc.build(story)
    print(f"  -> {os.path.join(OUT_DIR, 'guideline_response.pdf')}")

# ============================================================
if __name__ == "__main__":
    print("Generating PDFs...")
    build_test_instructions()
    build_architecture()
    build_compliance()
    build_guideline_response()
    print("Done.")
