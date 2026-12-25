import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:lpu_notes/ui/core/widgets/app_footer.dart';
import 'package:lpu_notes/ui/core/widgets/sticky_footer_scroll_view.dart';

class _InfoSectionData {
  const _InfoSectionData({
    required this.icon,
    required this.title,
    required this.paragraphs,
  });

  final IconData icon;
  final String title;
  final List<String> paragraphs;
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _EditorialInfoView(
      eyebrow: 'ABOUT LPU NOTES',
      title: 'Built so LPU students spend time learning, not hunting lost PDFs.',
      subtitle:
          'LPU Notes is a community-first study hub designed around Lovely Professional University schools, curriculum schemes, semesters, and syllabi.',
      calloutTitle: 'How the platform stays fast, structured & student-friendly',
      calloutBody:
          'Guest users can explore every LPU school, stream, semester, and syllabus freely with zero ads or paywalls. '
          'Signing in with Google unlocks PDF reading, exam offline pinning, compressed uploads, upvoting, and suggesting missing syllabi or folders.',
      extraHeaderWidget: Card(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.mail_outline_rounded,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Questions, Feedback or Reach Out Directly',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Built and maintained for fellow LPU students. Reach out anytime for curriculum additions, moderation help, bug reports, or collaboration:',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ),
                          child: const SelectableText(
                            AppFooter.contactEmail,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () async {
                            await Clipboard.setData(
                              const ClipboardData(text: AppFooter.contactEmail),
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Copied ${AppFooter.contactEmail}',
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Copy Email'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      sections: const [
        _InfoSectionData(
          icon: Icons.account_tree_outlined,
          title: 'Flexible Curriculum Structure',
          paragraphs: [
            'University degrees evolve across batches and specializations. LPU Notes supports schemes with semesters, direct semesters under programs, shared course links (so common subjects like Python Programming INT108 stay synced across streams), and subfolders for PYQs or lab manuals.',
            'Course syllabus blocks and exam tips appear cleanly whenever contributed — subjects without one yet never show awkward empty boxes.',
          ],
        ),
        _InfoSectionData(
          icon: Icons.offline_bolt_outlined,
          title: 'Built-In Scan Optimization & Encrypted Offline Cache',
          paragraphs: [
            'Photos of handwritten notes can be bundled into compact PDFs directly on your device, and heavy scanned PDFs can be optimized before submission so classmates on mobile data load pages quickly.',
            'Opened study materials can be pinned inside an AES-256-GCM encrypted browser/app vault keyed by SHA-256 digest, avoiding repetitive downloads during mid-terms and end-terms.',
          ],
        ),
        _InfoSectionData(
          icon: Icons.verified_user_outlined,
          title: 'Peer Moderation & Academic Independence',
          paragraphs: [
            'Student uploads enter a moderation queue before becoming publicly visible, keeping folders organized, readable, and free of duplicates or spam.',
            'Disclaimer: LPU Notes is an independent, open-source student community initiative and is not an official portal of Lovely Professional University.',
          ],
        ),
      ],
    );
  }
}

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _EditorialInfoView(
      eyebrow: 'PRIVACY POLICY · UPDATED DEC 2026',
      title: 'Simple, minimal data collection — zero ads or tracking profiles.',
      subtitle:
          'We only collect the minimum account identity required to keep uploads safe, prevent spam, and let you pin notes or contribute curriculum updates.',
      calloutTitle: 'Plain-English Summary',
      calloutBody:
          'Browsing schools, programs, semesters, and syllabi as a Guest requires no account. '
          'When you sign in with Google, we store only your display name, email, and Firebase UID for authentication, role checks, and upload attribution.',
      sections: [
        _InfoSectionData(
          icon: Icons.badge_outlined,
          title: '1. Information We Collect',
          paragraphs: [
            'Google Sign-In profile data: When you authenticate with Google via Firebase Authentication, we receive your name, email address, and profile UID to associate your upvotes, folder suggestions, and note uploads.',
            'Guest local preferences: Recent visited course shortcuts and Light/Dark theme selection are saved locally on your device using browser storage / SharedPreferences and are never sold to third parties.',
          ],
        ),
        _InfoSectionData(
          icon: Icons.lock_outline_rounded,
          title: '2. Offline Study Cache & Content Security',
          paragraphs: [
            'Materials you cache inside LPU Notes are encrypted with AES-256-GCM inside your browser (OPFS / IndexedDB) or application support directory so files stay available offline within the app.',
            'PDF files are stored privately in Cloudflare R2 and streamed only after authenticating your Firebase session token.',
          ],
        ),
        _InfoSectionData(
          icon: Icons.cookie_outlined,
          title: '3. Third-Party Services & Firebase Analytics',
          paragraphs: [
            'LPU Notes uses Google Firebase (Authentication, Cloud Firestore in asia-south2 Delhi, Firebase Hosting, and Firebase Analytics) and Cloudflare (Workers & R2) to operate and improve the platform.',
            'Aggregate usage analytics: On Web, Android, iOS, and macOS, Firebase Analytics records pseudonymous interaction events (screen views, course visits, document opens/downloads, search terms, and uploads) using an app instance identifier (or standard analytics cookies on Web) to see which subjects need better study material coverage.',
            'Zero ads or personal ad tracking: We disable Advertising ID (AD_ID) collection on Android, never log student names, emails, or file contents to analytics, and never run behavioral advertising trackers or sell student data.',
          ],
        ),
        _InfoSectionData(
          icon: Icons.delete_outline_rounded,
          title: '4. Data Deletion, Corrections & Contact',
          paragraphs: [
            'You can permanently delete your LPU Notes account, Firestore user profile, bookmarks, and device offline cache anytime inside the app under Account Menu -> Profile & Account -> Delete account & data.',
            'If you no longer have the app installed, or wish to request removal of a specific uploaded document, email ${AppFooter.contactEmail} from your registered Google address.',
          ],
        ),
      ],
    );
  }
}

class TermsOfUseScreen extends StatelessWidget {
  const TermsOfUseScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const _EditorialInfoView(
      eyebrow: 'TERMS OF USE · UPDATED DEC 2026',
      title: 'Fair academic sharing guidelines for a helpful campus community.',
      subtitle:
          'By browsing, uploading notes, or reading materials on LPU Notes, you agree to respect academic integrity, copyright law, and fellow learners.',
      calloutTitle: 'Community Standard',
      calloutBody:
          'Share only notes, summaries, lab manuals, syllabi, or question papers you created or have the right to distribute for educational study. '
          'Never upload private exams currently in progress, personal student records, or commercial pirated textbooks.',
      sections: [
        _InfoSectionData(
          icon: Icons.menu_book_outlined,
          title: '1. Educational Purpose & In-App Access',
          paragraphs: [
            'Materials hosted on LPU Notes are provided solely for personal academic revision by students. Authenticated readers display subtle session watermarks and restrict external bulk export.',
            'We do not guarantee uninterrupted availability or absolute accuracy of student-contributed notes — always cross-verify official dates, exam blueprints, and grading rules with your university announcements.',
          ],
        ),
        _InfoSectionData(
          icon: Icons.fact_check_outlined,
          title: '2. Uploads, Moderation & Attribution',
          paragraphs: [
            'Every uploaded file enters a moderation queue prior to public listing. Moderators and admins may edit titles/folders, reject duplicates or low-legibility scans, or remove flagged content.',
            'By submitting public study materials or syllabus unit lists, you confirm you hold permission to share them with students and grant LPU Notes a non-exclusive license to host, compress, and stream them to signed-in users.',
          ],
        ),
        _InfoSectionData(
          icon: Icons.gavel_rounded,
          title: '3. Copyright, Takedowns & Misuse',
          paragraphs: [
            'Attempting to scrape protected PDF streams, bypass authentication, upload malware, or impersonate university staff may result in immediate account suspension.',
            'Copyright owners or faculty requesting content removal can contact ${AppFooter.contactEmail} with the material title or URL for prompt review and deletion.',
          ],
        ),
        _InfoSectionData(
          icon: Icons.school_outlined,
          title: '4. No Official University Affiliation',
          paragraphs: [
            'LPU Notes is an independent open-source student tool and is not officially endorsed, operated, or guaranteed by Lovely Professional University.',
          ],
        ),
      ],
    );
  }
}

class DeleteAccountInfoScreen extends StatelessWidget {
  const DeleteAccountInfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _EditorialInfoView(
      eyebrow: 'ACCOUNT & DATA DELETION',
      title: 'How to delete your LPU Notes account & personal data.',
      subtitle:
          'Applies to LPU Notes: Study & Exam Hub (published by Community Console / ${AppFooter.contactEmail}).',
      calloutTitle: 'Self-Service In-App Deletion or Email Request',
      calloutBody:
          'You can delete your account instantly from inside your Student Profile, or request manual deletion via ${AppFooter.contactEmail} if you have already uninstalled the app.',
      extraHeaderWidget: Card(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.3),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Already signed in? Delete your account directly on your Profile page.',
              ),
              FilledButton.icon(
                onPressed: () => context.go('/profile'),
                icon: const Icon(Icons.person_outline_rounded, size: 18),
                label: const Text('Go to Profile'),
              ),
            ],
          ),
        ),
      ),
      sections: const [
        _InfoSectionData(
          icon: Icons.phone_android_rounded,
          title: '1. Delete Inside the App (Immediate)',
          paragraphs: [
            '1. Open LPU Notes: Study & Exam Hub on Android or Web and sign in with your Google Account.',
            '2. Tap your Account chip in the top-right header and choose Profile & Account.',
            '3. Tap Delete account & data, review the summary, and confirm Delete permanently.',
          ],
        ),
        _InfoSectionData(
          icon: Icons.mail_outline_rounded,
          title: '2. Request Deletion After Uninstalling',
          paragraphs: [
            'Email ${AppFooter.contactEmail} from your registered Google email address with the subject "Delete LPU Notes Account". Requests are verified and completed within 7 days.',
          ],
        ),
        _InfoSectionData(
          icon: Icons.delete_sweep_outlined,
          title: '3. Data Deleted vs. Data Retained',
          paragraphs: [
            'Permanently deleted: Your Firebase Authentication account, Cloud Firestore profile document (display name, email address, photo URL, academic stream/semester preferences), saved bookmarks, and local AES-256-GCM encrypted offline cache.',
            'Retained without personal profile binding: Previously approved public study materials and syllabus nodes remain in the student library unless you also ask ${AppFooter.contactEmail} to take down a specific uploaded file. Aggregate Firebase Analytics telemetry does not store your email or personal profile and is subject to standard Google Analytics retention windows.',
          ],
        ),
      ],
    );
  }
}

class _EditorialInfoView extends StatelessWidget {
  const _EditorialInfoView({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.calloutTitle,
    required this.calloutBody,
    required this.sections,
    this.extraHeaderWidget,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final String calloutTitle;
  final String calloutBody;
  final List<_InfoSectionData> sections;
  final Widget? extraHeaderWidget;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return StickyFooterScrollView(
      maxWidth: 920,
      topPadding: 20,
      children: [
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => context.go('/explore'),
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Back to Explore'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: isDark
                      ? const [Color(0xFF171717), Color(0xFF21180F)]
                      : const [Color(0xFFFFF7ED), Color(0xFFF1F5F9)],
                ),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      eyebrow,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    child: Text(title, style: theme.textTheme.headlineSmall),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          calloutTitle,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          calloutBody,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (extraHeaderWidget != null) ...[
              const SizedBox(height: 14),
              extraHeaderWidget!,
            ],
            const SizedBox(height: 16),
            for (final section in sections) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              section.icon,
                              size: 19,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                section.title,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      for (var i = 0; i < section.paragraphs.length; i++) ...[
                        Text(
                          section.paragraphs[i],
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.55,
                          ),
                        ),
                        if (i < section.paragraphs.length - 1)
                          const SizedBox(height: 10),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
    );
  }
}
