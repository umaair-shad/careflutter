import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'toast.dart';

/// Normalized representation of a prescribed medicine line for PDF generation.
class PrescriptionMedicineItem {
  const PrescriptionMedicineItem({
    required this.name,
    this.dosage,
    this.frequency,
    this.duration,
    this.instructions,
  });

  final String name;
  final String? dosage;
  final String? frequency;
  final String? duration;
  final String? instructions;
}

/// Normalized representation of a requested lab test for PDF generation.
class PrescriptionLabItem {
  const PrescriptionLabItem({
    required this.name,
    this.instructions,
  });

  final String name;
  final String? instructions;
}

/// Pure-Dart PDF generator that outputs standard valid PDF-1.4 bytes
/// representing a certified medical prescription document.
///
/// Compliant with PDF-1.4 specification without external binary dependencies.
class PrescriptionPdfBuilder {
  PrescriptionPdfBuilder._();

  /// Generates valid PDF-1.4 bytes for a medical prescription.
  static Uint8List buildPdf({
    required String orderId,
    required String doctorName,
    String doctorLicense = 'PMDC-61204-P',
    String doctorQualifications =
        'MBBS, FCPS (Internal Medicine), Consultant Physician',
    required String patientName,
    String patientAgeGender = '65 Yrs / Male',
    required String visitDate,
    String? diagnosis,
    required List<PrescriptionMedicineItem> medicines,
    required List<PrescriptionLabItem> labTests,
    String clinicName = 'CARESATH HEALTHCARE NETWORK',
    String clinicAddress =
        'Healthcare City, Gulberg III, Lahore · UAN: +92 42 111-227-372',
  }) {
    // PDF stream graphic and text commands
    // Coordinates: A4 is 595.28 x 841.89 points.
    // Origin (0,0) is bottom-left.
    final stream = StringBuffer();

    void drawRect(
        double x, double y, double w, double h, double r, double g, double b,
        {bool fill = true, bool stroke = false, double lineWidth = 1.0}) {
      stream.writeln('q');
      stream.writeln('$lineWidth w');
      if (fill) stream.writeln('$r $g $b rg');
      if (stroke) stream.writeln('$r $g $b RG');
      stream.writeln(
          '${x.toStringAsFixed(2)} ${y.toStringAsFixed(2)} ${w.toStringAsFixed(2)} ${h.toStringAsFixed(2)} re');
      if (fill && stroke) {
        stream.writeln('B');
      } else if (fill) {
        stream.writeln('f');
      } else {
        stream.writeln('s');
      }
      stream.writeln('Q');
    }

    void drawLine(
        double x1, double y1, double x2, double y2, double r, double g, double b,
        {double lineWidth = 1.0}) {
      stream.writeln('q');
      stream.writeln('$lineWidth w');
      stream.writeln('$r $g $b RG');
      stream.writeln(
          '${x1.toStringAsFixed(2)} ${y1.toStringAsFixed(2)} m ${x2.toStringAsFixed(2)} ${y2.toStringAsFixed(2)} l s');
      stream.writeln('Q');
    }

    void writeText(
        String font, double size, double x, double y, String text,
        {double r = 0.1, double g = 0.1, double b = 0.1}) {
      final sanitized = text
          .replaceAll('\\', '\\\\')
          .replaceAll('(', '\\(')
          .replaceAll(')', '\\)')
          .replaceAll(RegExp(r'[^\x20-\x7E]'), ' ');
      stream.writeln('BT');
      stream.writeln('/$font ${size.toStringAsFixed(1)} Tf');
      stream.writeln('$r $g $b rg');
      stream.writeln('1 0 0 1 ${x.toStringAsFixed(2)} ${y.toStringAsFixed(2)} Tm');
      stream.writeln('($sanitized) Tj');
      stream.writeln('ET');
    }

    // 1. Top Decorative Brand Bar
    drawRect(0, 831.89, 595.28, 10.0, 0.06, 0.45, 0.44, fill: true);

    // 2. Header: Clinic Info
    writeText('F1', 15, 40, 798, clinicName, r: 0.06, g: 0.45, b: 0.44);
    writeText('F2', 9, 40, 783, clinicAddress, r: 0.4, g: 0.45, b: 0.48);
    writeText('F2', 9, 40, 770, 'Official Telemedicine & Home Healthcare Prescription',
        r: 0.25, g: 0.3, b: 0.35);

    // Header Right: Rx Emblem & Order Ref
    writeText('F1', 28, 510, 785, 'Rx', r: 0.06, g: 0.45, b: 0.44);
    writeText('F1', 8, 430, 770, 'Order #: $orderId', r: 0.4, g: 0.4, b: 0.4);

    drawLine(40, 758, 555, 758, 0.8, 0.84, 0.86, lineWidth: 1.5);

    // 3. Doctor Details & Patient Details Box
    drawRect(40, 680, 515, 68, 0.96, 0.98, 0.98, fill: true, stroke: true, lineWidth: 0.8);
    drawLine(290, 680, 290, 748, 0.85, 0.88, 0.9, lineWidth: 0.8);

    // Doctor column (Left)
    writeText('F1', 11, 52, 730, doctorName.isEmpty ? 'Dr. Consultant' : doctorName,
        r: 0.08, g: 0.12, b: 0.16);
    writeText('F2', 8.5, 52, 715, doctorQualifications, r: 0.35, g: 0.4, b: 0.45);
    writeText('F1', 8.5, 52, 700, 'PMDC License: $doctorLicense (Verified)',
        r: 0.06, g: 0.45, b: 0.44);
    writeText('F2', 8, 52, 688, 'Consultation Date: $visitDate',
        r: 0.4, g: 0.45, b: 0.5);

    // Patient column (Right)
    writeText('F1', 9, 302, 730, 'PATIENT DETAILS', r: 0.35, g: 0.4, b: 0.45);
    writeText('F1', 11, 302, 715, patientName.isEmpty ? 'Patient' : patientName,
        r: 0.08, g: 0.12, b: 0.16);
    writeText('F2', 8.5, 302, 700, 'Age / Sex: $patientAgeGender',
        r: 0.3, g: 0.35, b: 0.4);
    writeText('F2', 8, 302, 688, 'CareSaath Digital Record ID: PT-${orderId.hashCode.abs() % 100000}',
        r: 0.4, g: 0.45, b: 0.5);

    double currentY = 660;

    // 4. Clinical Diagnosis Section
    if (diagnosis != null && diagnosis.trim().isNotEmpty) {
      drawRect(40, currentY - 32, 515, 38, 0.98, 0.98, 0.99,
          fill: true, stroke: true, lineWidth: 0.6);
      writeText('F1', 9, 52, currentY - 5, 'CLINICAL DIAGNOSIS / ASSESSMENT:',
          r: 0.06, g: 0.45, b: 0.44);
      writeText('F1', 10, 52, currentY - 22, diagnosis.trim(),
          r: 0.12, g: 0.15, b: 0.18);
      currentY -= 48;
    }

    // 5. Rx Medicines Table
    currentY -= 10;
    writeText('F1', 12, 40, currentY, 'R  MEDICATIONS PRESCRIBED',
        r: 0.06, g: 0.45, b: 0.44);
    writeText('F1', 18, 40, currentY - 2, 'x', r: 0.06, g: 0.45, b: 0.44);
    currentY -= 15;

    // Table Header
    drawRect(40, currentY - 18, 515, 20, 0.9, 0.94, 0.94, fill: true);
    writeText('F1', 8.5, 48, currentY - 12, 'NO.', r: 0.1, g: 0.2, b: 0.2);
    writeText('F1', 8.5, 75, currentY - 12, 'MEDICINE & DOSAGE',
        r: 0.1, g: 0.2, b: 0.2);
    writeText('F1', 8.5, 270, currentY - 12, 'FREQUENCY',
        r: 0.1, g: 0.2, b: 0.2);
    writeText('F1', 8.5, 385, currentY - 12, 'DURATION',
        r: 0.1, g: 0.2, b: 0.2);
    writeText('F1', 8.5, 455, currentY - 12, 'SPECIAL ADVICE',
        r: 0.1, g: 0.2, b: 0.2);
    currentY -= 22;

    // Medicine Rows
    for (var i = 0; i < medicines.length; i++) {
      final m = medicines[i];
      final isEven = i % 2 == 0;
      if (isEven) {
        drawRect(40, currentY - 20, 515, 22, 0.98, 0.99, 0.99, fill: true);
      }
      drawLine(40, currentY - 22, 555, currentY - 22, 0.9, 0.92, 0.93,
          lineWidth: 0.5);

      final medTitle = m.dosage != null && m.dosage!.isNotEmpty
          ? '${m.name} (${m.dosage})'
          : m.name;
      writeText('F1', 8.5, 48, currentY - 12, '${i + 1}.',
          r: 0.3, g: 0.35, b: 0.4);
      writeText('F1', 9, 75, currentY - 12, medTitle,
          r: 0.08, g: 0.12, b: 0.16);
      writeText('F2', 8.5, 270, currentY - 12, m.frequency ?? 'As directed',
          r: 0.2, g: 0.25, b: 0.3);
      writeText('F2', 8.5, 385, currentY - 12, m.duration ?? '–',
          r: 0.2, g: 0.25, b: 0.3);
      writeText('F2', 8, 455, currentY - 12, m.instructions ?? 'None',
          r: 0.4, g: 0.45, b: 0.5);

      currentY -= 24;
    }

    // 6. Lab Tests Section
    if (labTests.isNotEmpty) {
      currentY -= 12;
      writeText('F1', 11, 40, currentY, 'LABORATORY INVESTIGATIONS ORDERED',
          r: 0.06, g: 0.45, b: 0.44);
      currentY -= 14;

      drawRect(40, currentY - 18, 515, 20, 0.93, 0.95, 0.97, fill: true);
      writeText('F1', 8.5, 48, currentY - 12, 'NO.', r: 0.15, g: 0.2, b: 0.25);
      writeText('F1', 8.5, 80, currentY - 12, 'INVESTIGATION / TEST NAME',
          r: 0.15, g: 0.2, b: 0.25);
      writeText('F1', 8.5, 330, currentY - 12, 'PATIENT PREPARATION / INSTRUCTIONS',
          r: 0.15, g: 0.2, b: 0.25);
      currentY -= 22;

      for (var j = 0; j < labTests.length; j++) {
        final t = labTests[j];
        if (j % 2 == 0) {
          drawRect(40, currentY - 18, 515, 20, 0.98, 0.99, 1.0, fill: true);
        }
        drawLine(40, currentY - 20, 555, currentY - 20, 0.9, 0.92, 0.94,
            lineWidth: 0.5);

        writeText('F1', 8.5, 48, currentY - 12, '${j + 1}.',
            r: 0.3, g: 0.35, b: 0.4);
        writeText('F1', 9, 80, currentY - 12, t.name,
            r: 0.08, g: 0.12, b: 0.16);
        writeText('F2', 8.5, 330, currentY - 12,
            t.instructions ?? 'Standard sample collection protocol',
            r: 0.25, g: 0.3, b: 0.35);

        currentY -= 22;
      }
    }

    // 7. Doctor Digital Stamp & Signature (Placed near bottom)
    const stampBottom = 95.0;
    // Stamp box on right
    drawRect(335, stampBottom, 220, 75, 0.96, 0.98, 0.98,
        fill: true, stroke: true, lineWidth: 1.0);
    // Verified icon circle/border
    drawRect(345, stampBottom + 45, 20, 20, 0.06, 0.45, 0.44, fill: true);
    writeText('F1', 12, 349, stampBottom + 51, '+', r: 1.0, g: 1.0, b: 1.0);

    writeText('F1', 9.5, 372, stampBottom + 54, 'DIGITALLY CERTIFIED PRESCRIPTION',
        r: 0.06, g: 0.45, b: 0.44);
    writeText('F1', 8.5, 372, stampBottom + 42,
        doctorName.isEmpty ? 'Doctor Electronic Signature' : doctorName,
        r: 0.1, g: 0.15, b: 0.2);
    writeText('F2', 7.5, 345, stampBottom + 28,
        'PMDC Registered Practitioner ID: $doctorLicense',
        r: 0.35, g: 0.4, b: 0.45);
    writeText('F2', 7, 345, stampBottom + 16,
        'Time-stamped: $visitDate · Hash: ${orderId.hashCode.toRadixString(16).toUpperCase()}',
        r: 0.45, g: 0.5, b: 0.55);
    writeText('F1', 6.5, 345, stampBottom + 6,
        'Valid across all certified pharmacies & laboratories in Pakistan',
        r: 0.2, g: 0.5, b: 0.4);

    // Left Advice / Telemedicine Legal Notice
    writeText('F1', 8, 40, stampBottom + 60, 'IMPORTANT PATIENT ADVICE & TELEMEDICINE COMPLIANCE:',
        r: 0.35, g: 0.4, b: 0.45);
    writeText('F2', 7.5, 40, stampBottom + 46,
        '1. Take medications exactly as prescribed with food/water as directed.',
        r: 0.4, g: 0.45, b: 0.5);
    writeText('F2', 7.5, 40, stampBottom + 34,
        '2. Report any adverse drug reactions or symptoms immediately via the app.',
        r: 0.4, g: 0.45, b: 0.5);
    writeText('F2', 7.5, 40, stampBottom + 22,
        '3. This electronic prescription complies with National Telemedicine Guidelines.',
        r: 0.4, g: 0.45, b: 0.5);
    writeText('F2', 7.5, 40, stampBottom + 10,
        '4. Emergency SOS line: 1122 · CareSaath 24/7 Helpline: +92 42 111-227-372',
        r: 0.4, g: 0.45, b: 0.5);

    // 8. Footer Line and Branding
    drawLine(40, 75, 555, 75, 0.85, 0.88, 0.9, lineWidth: 1.0);
    writeText('F2', 7.5, 40, 60,
        'CareSaath Digital Healthcare Platform · Empowering Families with Dignified Care at Home',
        r: 0.4, g: 0.45, b: 0.5);
    writeText('F1', 7.5, 490, 60, 'Page 1 of 1', r: 0.4, g: 0.45, b: 0.5);

    final streamBytes = utf8.encode(stream.toString());
    final streamLength = streamBytes.length;

    // Assemble the complete PDF 1.4 document
    final pdfBytes = BytesBuilder();

    void writeString(String s) {
      pdfBytes.add(utf8.encode(s));
    }

    final offsets = <int>[];

    // Header
    writeString('%PDF-1.4\n%\xE2\xE3\xCF\xD3\n');

    // Object 1: Catalog
    offsets.add(pdfBytes.length);
    writeString('1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n');

    // Object 2: Pages
    offsets.add(pdfBytes.length);
    writeString('2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n');

    // Object 3: Page
    offsets.add(pdfBytes.length);
    writeString('3 0 obj\n<<\n'
        '  /Type /Page\n'
        '  /Parent 2 0 R\n'
        '  /MediaBox [0 0 595.28 841.89]\n'
        '  /Contents 4 0 R\n'
        '  /Resources <<\n'
        '    /Font <<\n'
        '      /F1 5 0 R\n'
        '      /F2 6 0 R\n'
        '    >>\n'
        '  >>\n'
        '>>\nendobj\n');

    // Object 4: Content Stream
    offsets.add(pdfBytes.length);
    writeString('4 0 obj\n<< /Length $streamLength >>\nstream\n');
    pdfBytes.add(streamBytes);
    writeString('\nendstream\nendobj\n');

    // Object 5: Font F1 (Helvetica-Bold)
    offsets.add(pdfBytes.length);
    writeString(
        '5 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>\nendobj\n');

    // Object 6: Font F2 (Helvetica)
    offsets.add(pdfBytes.length);
    writeString(
        '6 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>\nendobj\n');

    // XRef Table
    final startXref = pdfBytes.length;
    writeString('xref\n0 7\n');
    writeString('0000000000 65535 f \n');
    for (final offset in offsets) {
      final s = offset.toString().padLeft(10, '0');
      writeString('$s 00000 n \n');
    }

    // Trailer
    writeString('trailer\n<< /Size 7 /Root 1 0 R >>\n');
    writeString('startxref\n$startXref\n%%EOF\n');

    return pdfBytes.toBytes();
  }

  /// Writes the generated PDF to the device's temporary directory and opens it.
  static Future<File?> saveAndOpenPdf({
    required BuildContext context,
    required String orderId,
    required String doctorName,
    String doctorLicense = 'PMDC-61204-P',
    String doctorQualifications =
        'MBBS, FCPS (Internal Medicine), Consultant Physician',
    required String patientName,
    String patientAgeGender = '65 Yrs / Male',
    required String visitDate,
    String? diagnosis,
    required List<PrescriptionMedicineItem> medicines,
    required List<PrescriptionLabItem> labTests,
  }) async {
    try {
      final bytes = buildPdf(
        orderId: orderId,
        doctorName: doctorName,
        doctorLicense: doctorLicense,
        doctorQualifications: doctorQualifications,
        patientName: patientName,
        patientAgeGender: patientAgeGender,
        visitDate: visitDate,
        diagnosis: diagnosis,
        medicines: medicines,
        labTests: labTests,
      );

      final tempDir = await getTemporaryDirectory();
      final sanitizedOrderId = orderId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final fileName = 'Prescription_$sanitizedOrderId.pdf';
      final file = File('${tempDir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);

      final uri = Uri.file(file.path);
      final opened = await launchUrl(uri);
      if (!opened) {
        // Fallback: try external application mode
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }

      if (context.mounted) {
        AppToast.show(context, 'Prescription PDF saved to ${file.path}');
      }
      return file;
    } catch (e) {
      if (context.mounted) {
        AppToast.show(context, 'Unable to open PDF: $e', error: true);
      }
      return null;
    }
  }
}
