import fs from 'node:fs';
import path from 'node:path';

const BASE_URL = 'https://lpunotes.web.app';
const CONTACT_EMAIL = 'appatankit@gmail.com';
const rootDir = path.resolve(
  path.dirname(new URL(import.meta.url).pathname),
  '../..',
);
const seedPath = path.join(rootDir, 'tools/seed_catalog/lpu_catalog_seed.json');
const webDir = path.join(rootDir, 'apps/flutter_app/web');
const seed = JSON.parse(fs.readFileSync(seedPath, 'utf8'));
const lastMod = (seed.updatedAt || '2026-12-12T00:00:00Z').slice(0, 10);

function escapeXml(value) {
  return String(value)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');
}

function buildSitemapXml() {
  const staticEntries = [
    { loc: `${BASE_URL}/`, changefreq: 'daily', priority: '1.0' },
    { loc: `${BASE_URL}/explore`, changefreq: 'daily', priority: '0.9' },
    { loc: `${BASE_URL}/contribute`, changefreq: 'weekly', priority: '0.7' },
    { loc: `${BASE_URL}/about`, changefreq: 'monthly', priority: '0.8' },
    { loc: `${BASE_URL}/privacy`, changefreq: 'monthly', priority: '0.5' },
    { loc: `${BASE_URL}/terms`, changefreq: 'monthly', priority: '0.5' },
    { loc: `${BASE_URL}/delete-account`, changefreq: 'monthly', priority: '0.4' },
  ];

  const courseEntries = Array.isArray(seed.courses)
    ? seed.courses
        .filter((c) => c && c.isVisible !== false && c.code)
        .map((c) => ({
          loc: `${BASE_URL}/course/${encodeURIComponent(c.code)}`,
          changefreq: 'weekly',
          priority: '0.8',
        }))
    : (seed.nodes || [])
        .filter((n) => n && n.isVisible !== false && !n.linkTargetId)
        .map((n) => ({
          loc: `${BASE_URL}/explore?node=${encodeURIComponent(n.id)}`,
          changefreq: 'weekly',
          priority: '0.6',
        }));

  const entries = [...staticEntries, ...courseEntries];
  const xml = [
    '<?xml version="1.0" encoding="UTF-8"?>',
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">',
    ...entries.map(
      (u) =>
        `  <url>\n    <loc>${escapeXml(u.loc)}</loc>\n    <lastmod>${lastMod}</lastmod>\n    <changefreq>${u.changefreq}</changefreq>\n    <priority>${u.priority}</priority>\n  </url>`,
    ),
    '</urlset>',
    '',
  ].join('\n');

  return { xml, count: entries.length };
}

function renderStaticHtmlPage({
  slug,
  title,
  description,
  eyebrow,
  heading,
  intro,
  calloutTitle,
  calloutBody,
  sections,
}) {
  const canonical = `${BASE_URL}/${slug}`;
  const cardsHtml = sections
    .map(
      (s) => `    <section class="card">
      <h2>${escapeXml(s.title)}</h2>
      ${s.paragraphs.map((p) => `<p>${p}</p>`).join('\n      ')}
    </section>`,
    )
    .join('\n');

  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>${escapeXml(title)} — LPU Notes</title>
  <meta name="description" content="${escapeXml(description)}">
  <meta name="robots" content="index, follow">
  <link rel="canonical" href="${canonical}">
  <meta property="og:type" content="website">
  <meta property="og:site_name" content="LPU Notes">
  <meta property="og:title" content="${escapeXml(title)} — LPU Notes">
  <meta property="og:description" content="${escapeXml(description)}">
  <meta property="og:url" content="${canonical}">
  <meta property="og:image" content="${BASE_URL}/icons/icon-512.png">
  <link rel="icon" type="image/png" href="/favicon.png">
  <style>
    :root {
      --bg: #f8f7f3;
      --surface: #ffffff;
      --surface-soft: #f3f0ea;
      --fg: #14181f;
      --muted: #5a6372;
      --border: #e2ddd3;
      --accent: #e86a2b;
      --accent-soft: rgba(232, 106, 43, 0.12);
    }
    @media (prefers-color-scheme: dark) {
      :root {
        --bg: #0b1016;
        --surface: #131a22;
        --surface-soft: #18212b;
        --fg: #f1f4f9;
        --muted: #9aa5b5;
        --border: #283443;
        --accent: #f38248;
        --accent-soft: rgba(243, 130, 72, 0.15);
      }
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      background: var(--bg);
      color: var(--fg);
      line-height: 1.6;
    }
    header {
      border-bottom: 1px solid var(--border);
      background: var(--surface);
    }
    .nav {
      max-width: 920px;
      margin: 0 auto;
      padding: 14px 20px;
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 16px;
      flex-wrap: wrap;
    }
    .brand {
      display: inline-flex;
      align-items: center;
      gap: 10px;
      text-decoration: none;
      color: var(--fg);
      font-weight: 800;
      font-size: 17px;
    }
    .badge {
      width: 30px;
      height: 30px;
      border-radius: 8px;
      background: linear-gradient(135deg, #e86a2b, #c94e14);
      color: #fff;
      display: grid;
      place-items: center;
      font-size: 12px;
      font-weight: 800;
    }
    .links {
      display: flex;
      gap: 14px;
      flex-wrap: wrap;
      align-items: center;
    }
    .links a {
      text-decoration: none;
      color: var(--muted);
      font-weight: 600;
      font-size: 14px;
    }
    .links a[aria-current="page"] { color: var(--accent); }
    .links a.cta {
      background: var(--accent);
      color: #fff;
      padding: 7px 13px;
      border-radius: 9px;
      font-weight: 700;
    }
    main {
      max-width: 920px;
      margin: 0 auto;
      padding: 28px 20px 44px;
      display: grid;
      gap: 14px;
    }
    .hero, .card {
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 18px;
      padding: 22px;
    }
    .eyebrow {
      display: inline-block;
      background: var(--accent-soft);
      color: var(--accent);
      font-size: 11px;
      font-weight: 800;
      letter-spacing: 0.05em;
      padding: 4px 10px;
      border-radius: 999px;
    }
    h1 { font-size: 26px; line-height: 1.25; margin: 12px 0 8px; letter-spacing: -0.02em; }
    h2 { font-size: 17px; margin: 0 0 8px; }
    p { margin: 0 0 10px; color: var(--muted); font-size: 15px; }
    p:last-child { margin-bottom: 0; }
    .callout {
      margin-top: 14px;
      background: var(--surface-soft);
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 14px;
    }
    .callout strong { display: block; margin-bottom: 4px; color: var(--fg); font-size: 14px; }
    footer {
      max-width: 920px;
      margin: 0 auto;
      padding: 0 20px 36px;
      color: var(--muted);
      font-size: 13px;
    }
    footer a { color: var(--accent); text-decoration: none; font-weight: 600; }
  </style>
</head>
<body>
  <header>
    <nav class="nav" aria-label="Primary navigation">
      <a class="brand" href="/explore"><span class="badge">LN</span><span>LPU Notes</span></a>
      <div class="links">
        <a href="/explore">Explore</a>
        <a href="/about"${slug === 'about' ? ' aria-current="page"' : ''}>About</a>
        <a href="/privacy"${slug === 'privacy' ? ' aria-current="page"' : ''}>Privacy Policy</a>
        <a href="/terms"${slug === 'terms' ? ' aria-current="page"' : ''}>Terms of Use</a>
        <a class="cta" href="/explore">Open App</a>
      </div>
    </nav>
  </header>
  <main>
    <article class="hero">
      <span class="eyebrow">${escapeXml(eyebrow)}</span>
      <h1>${escapeXml(heading)}</h1>
      <p>${escapeXml(intro)}</p>
      <div class="callout">
        <strong>${escapeXml(calloutTitle)}</strong>
        <p>${escapeXml(calloutBody)}</p>
      </div>
    </article>
${cardsHtml}
  </main>
  <footer>
    LPU Notes — Independent community platform for Lovely Professional University students.
    Contact: <a href="mailto:${CONTACT_EMAIL}">${CONTACT_EMAIL}</a> ·
    <a href="/sitemap.xml">Sitemap</a> ·
    <a href="https://github.com/Ankitkj1999/lpu-notes">GitHub</a>
  </footer>
</body>
</html>
`;
}

const staticHtmlPages = [
  {
    file: 'about.html',
    slug: 'about',
    title: 'About & Contact',
    description:
      'About LPU Notes — student-built academic study materials, syllabi, PYQs, offline caching, and direct contact info.',
    eyebrow: 'ABOUT LPU NOTES',
    heading: 'Built so LPU students spend time learning, not hunting lost PDFs.',
    intro:
      'LPU Notes organizes lecture notes, slides, previous year question papers (PYQs), lab manuals, and course syllabi across Lovely Professional University schools, curriculum schemes, and semesters.',
    calloutTitle: 'Direct Contact & Feedback',
    calloutBody: `Have missing streams, curriculum schemes, syllabus updates, moderation requests, or suggestions? Email ${CONTACT_EMAIL} anytime or submit directly inside the app.`,
    sections: [
      {
        title: 'Flexible Curriculum Structure',
        paragraphs: [
          'LPU Notes models School -> Program -> Curriculum Scheme (optional) -> Semester -> Course -> Subfolder, with shared course links so common subjects stay synced across streams.',
          'Course syllabus blocks and exam tips appear cleanly whenever present without cluttering empty pages.',
        ],
      },
      {
        title: 'Smart Upload Compression & Encrypted Exam Cache',
        paragraphs: [
          'Handwritten photos bundle cleanly into compact PDFs on-device and bloated scanned PDFs can be optimized prior to moderation.',
          'Materials pinned inside the app are encrypted with AES-256-GCM in your browser/app vault for reliable offline exam revision.',
        ],
      },
      {
        title: 'Community Moderation & Disclaimer',
        paragraphs: [
          'Guest browsing requires no login. Student uploads are moderated before publishing. Contact: <a href="mailto:appatankit@gmail.com">appatankit@gmail.com</a>.',
          'LPU Notes is an independent student project and is not an official Lovely Professional University portal.',
        ],
      },
    ],
  },
  {
    file: 'privacy.html',
    slug: 'privacy',
    title: 'Privacy Policy',
    description:
      'LPU Notes Privacy Policy covering Google Sign-In authentication, encrypted local offline cache, and data deletion requests.',
    eyebrow: 'PRIVACY POLICY · UPDATED DEC 2026',
    heading: 'Simple, minimal data collection — zero ads or tracking profiles.',
    intro:
      'Guest browsing requires no login. We collect only the minimum identity data needed when you sign in with Google to read PDFs, upload materials, upvote, or contribute syllabi.',
    calloutTitle: 'Plain-English Summary',
    calloutBody:
      'When you use Google Sign-In, we store only your display name, email, and Firebase UID for authentication, access control, and upload attribution. We never sell student emails or run ad trackers.',
    sections: [
      {
        title: '1. Information We Collect',
        paragraphs: [
          'Google Sign-In provides your name, email address, and Firebase UID when you authenticate.',
          'Recent courses and theme settings are stored locally on your device via browser storage / SharedPreferences.',
        ],
      },
      {
        title: '2. Storage, Encryption & Infrastructure',
        paragraphs: [
          'Offline study materials are stored locally with AES-256-GCM encryption. Uploaded PDFs reside in private Cloudflare R2 storage behind Firebase-verified Worker tokens, while metadata uses Cloud Firestore (asia-south2 Delhi).',
        ],
      },
      {
        title: '3. Usage Telemetry & Firebase Analytics',
        paragraphs: [
          'LPU Notes uses Google Firebase Analytics (on Web, Android, iOS, and macOS) to measure aggregate feature usage—such as screens visited, course pages opened, document views/downloads, and search terms—so we can prioritize missing study materials and fix usability issues.',
          'Analytics relies on a pseudonymous app instance identifier (and standard analytics cookies on Web). Advertising ID (AD_ID) collection is disabled on Android, no student names, emails, or uploaded file contents are logged to analytics, and we never run behavioral advertising or sell student data.',
        ],
      },
      {
        title: '4. Account & Content Deletion Requests',
        paragraphs: [
          'To request removal of uploaded documents or deletion of your account profile, contact <a href="mailto:appatankit@gmail.com">appatankit@gmail.com</a>.',
        ],
      },
    ],
  },
  {
    file: 'terms.html',
    slug: 'terms',
    title: 'Terms of Use',
    description:
      'LPU Notes Terms of Use governing fair academic note sharing, moderation review, and copyright takedown requests.',
    eyebrow: 'TERMS OF USE · UPDATED DEC 2026',
    heading: 'Fair academic sharing guidelines for a helpful campus community.',
    intro:
      'By browsing or contributing to LPU Notes, you agree to share only educational content you created or have permission to distribute for student revision.',
    calloutTitle: 'Community Standard',
    calloutBody:
      'Share original notes, slides, public syllabi, lab manuals, and past papers. Never upload live exam papers, private student records, or pirated commercial textbooks.',
    sections: [
      {
        title: '1. Educational Use & Attribution',
        paragraphs: [
          'Materials are provided for personal study only. Always verify official academic circulars and syllabi directly with university faculty.',
        ],
      },
      {
        title: '2. Moderation & Quality Review',
        paragraphs: [
          'Every uploaded file is queued for moderator verification prior to public visibility. Moderators may edit titles or remove duplicates and low-quality scans.',
        ],
      },
      {
        title: '3. Copyright & Takedowns',
        paragraphs: [
          'Rights holders requesting prompt removal of content can email <a href="mailto:appatankit@gmail.com">appatankit@gmail.com</a> with the material title or node URL.',
        ],
      },
    ],
  },
  {
    file: 'delete-account.html',
    slug: 'delete-account',
    title: 'Account & Data Deletion',
    description:
      'Step-by-step instructions to delete your LPU Notes: Study & Exam Hub account and personal data.',
    eyebrow: 'ACCOUNT & DATA DELETION',
    heading: 'How to delete your LPU Notes: Study & Exam Hub account and data.',
    intro:
      'For users of LPU Notes: Study & Exam Hub (Community Console / appatankit@gmail.com). Delete your account instantly in-app or request removal below.',
    calloutTitle: 'Self-Service & Email Deletion',
    calloutBody:
      'Signed-in users can delete their account anytime inside the app under Account Menu -> Profile & Account -> Delete account & data. Uninstalled users may request deletion via appatankit@gmail.com.',
    sections: [
      {
        title: '1. Steps to Delete Your Account',
        paragraphs: [
          '<strong>In-App (Immediate):</strong> Open <strong>LPU Notes: Study &amp; Exam Hub</strong>, tap your account chip (top-right) -> <strong>Profile &amp; Account</strong> -> <strong>Delete account &amp; data</strong> -> confirm <strong>Delete permanently</strong>.',
          '<strong>After Uninstalling (Within 7 Days):</strong> Send an email from your registered Google address to <a href="mailto:appatankit@gmail.com">appatankit@gmail.com</a> with subject <em>Delete LPU Notes Account</em>.',
        ],
      },
      {
        title: '2. Data Deleted vs. Data Retained',
        paragraphs: [
          '<strong>Permanently Deleted Immediately:</strong> Firebase Authentication credentials, Cloud Firestore user profile (name, email, photo URL, academic preferences), bookmarks, and local AES-256-GCM encrypted offline PDF cache.',
          '<strong>Retained (Optional Public Contributions):</strong> Previously approved public lecture notes and syllabus nodes remain in the student catalog unless you ask <a href="mailto:appatankit@gmail.com">appatankit@gmail.com</a> to remove specific uploaded files. Aggregate Firebase Analytics telemetry does not store your email or personal profile; no ad tracking or hidden ad retention periods exist.',
        ],
      },
    ],
  },
];

const isCheck = process.argv.includes('--check');
const { xml: sitemapXml, count: sitemapCount } = buildSitemapXml();
const outputs = [
  { path: path.join(webDir, 'sitemap.xml'), content: sitemapXml, label: `sitemap.xml (${sitemapCount} URLs)` },
  ...staticHtmlPages.map((p) => ({
    path: path.join(webDir, p.file),
    content: renderStaticHtmlPage(p),
    label: p.file,
  })),
];

for (const out of outputs) {
  if (isCheck) {
    const existing = fs.existsSync(out.path)
      ? fs.readFileSync(out.path, 'utf8')
      : '';
    if (existing !== out.content) {
      console.error(
        `${out.label} is out of date. Run: node tools/seed_catalog/generate_seo_files.mjs`,
      );
      process.exit(1);
    }
  } else {
    fs.writeFileSync(out.path, out.content, 'utf8');
  }
}

console.log(
  isCheck
    ? `SEO files valid: ${outputs.map((o) => o.label).join(', ')}`
    : `Generated SEO files: ${outputs.map((o) => o.label).join(', ')}`,
);
