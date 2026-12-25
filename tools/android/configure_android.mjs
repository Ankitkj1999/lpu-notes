import fs from 'node:fs';
import path from 'node:path';

export const APP_ID = 'com.lpunotes.lpu_notes';
export const APP_LABEL = 'LPU Notes';
export const MIN_SDK = 24;
export const TARGET_SDK = 35;

export const PROGUARD_RULES = `# Flutter Engine & Plugin Wrappers
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugin.common.** { *; }

# Keep JNI native signatures (pdfrx / PDFium / cryptography)
-keepclasseswithmembernames class * {
    native <methods>;
}
-keep class com.espresso3389.pdfrx.** { *; }
-keep class jp.espresso3389.pdfrx.** { *; }

# Keep screen_protector FLAG_SECURE hooks
-keep class com.prongbang.screen_protector.** { *; }

# Keep Credential Manager & Google Sign-In classes
-keep class androidx.credentials.** { *; }
-keep class com.google.android.libraries.identity.googleid.** { *; }

# Flutter embedding references Play Core deferred components optionally when unused
-dontwarn com.google.android.play.core.**
`;

export function replaceNamedBlock(source, blockName, replacement) {
  const re = new RegExp(`(^|\\n)[ \\t]*${blockName}\\s*\\{`);
  const m = re.exec(source);
  if (!m) {
    throw new Error(`Could not find ${blockName} { ... } block`);
  }
  const blockStart = m.index + (m[1] ? m[1].length : 0);
  const openBraceIdx = source.indexOf('{', blockStart);
  let depth = 0;
  let quote = null;
  let escaped = false;

  for (let i = openBraceIdx; i < source.length; i++) {
    const ch = source[i];
    const next = source[i + 1];
    if (escaped) {
      escaped = false;
      continue;
    }
    if (quote) {
      if (ch === '\\') escaped = true;
      else if (ch === quote) quote = null;
      continue;
    }
    if (ch === '/' && next === '/') {
      const eol = source.indexOf('\n', i + 2);
      if (eol === -1) break;
      i = eol;
      continue;
    }
    if (ch === '/' && next === '*') {
      const closeComment = source.indexOf('*/', i + 2);
      if (closeComment === -1) break;
      i = closeComment + 1;
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
    } else if (ch === '{') {
      depth++;
    } else if (ch === '}') {
      depth--;
      if (depth === 0) {
        return source.slice(0, blockStart) + replacement + source.slice(i + 1);
      }
    }
  }
  throw new Error(`Unclosed ${blockName} { ... } block`);
}

export function patchRootBuildGradle(source, { isKotlinDsl }) {
  if (source.includes('if (name == "screen_protector")') || source.includes("project.name == 'screen_protector'")) {
    return source;
  }
  const snippet = isKotlinDsl
    ? `
// Workaround for screen_protector 1.5.x on AGP 9 + android.builtInKotlin=false (Issue #77)
subprojects {
    if (name == "screen_protector") {
        pluginManager.withPlugin("com.android.library") {
            if (!pluginManager.hasPlugin("org.jetbrains.kotlin.android")) {
                apply(plugin = "kotlin-android")
            }
            tasks.withType(org.jetbrains.kotlin.gradle.tasks.KotlinCompile::class.java).configureEach {
                compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
            }
        }
    }
}
`
    : `
// Workaround for screen_protector 1.5.x on AGP 9 + android.builtInKotlin=false (Issue #77)
subprojects {
    if (name == 'screen_protector') {
        pluginManager.withPlugin('com.android.library') {
            if (!pluginManager.hasPlugin('org.jetbrains.kotlin.android')) {
                apply plugin: 'kotlin-android'
            }
        }
    }
}
`;
  const evalMarker = 'subprojects {\n    project.evaluationDependsOn(":app")';
  if (source.includes(evalMarker)) {
    return source.replace(evalMarker, `${snippet.trimStart()}\n${evalMarker}`);
  }
  return `${source.trimEnd()}\n${snippet}`;
}

export function patchBuildGradleKts(source, { hasKeyProperties }) {
  let out = source;

  if (!out.includes('import java.util.Properties')) {
    out = `import java.io.FileInputStream\nimport java.util.Properties\n\n${out}`;
  }

  out = out.replace(/namespace\s*=\s*"[^"]*"/, `namespace = "${APP_ID}"`);
  out = out.replace(
    /applicationId\s*=\s*"[^"]*"/,
    `applicationId = "${APP_ID}"`,
  );
  out = out.replace(
    /compileSdk\s*=\s*flutter\.compileSdkVersion/,
    `compileSdk = maxOf(flutter.compileSdkVersion, ${TARGET_SDK})`,
  );
  out = out.replace(
    /minSdk\s*=\s*flutter\.minSdkVersion/,
    `minSdk = maxOf(flutter.minSdkVersion, ${MIN_SDK})`,
  );
  out = out.replace(
    /targetSdk\s*=\s*flutter\.targetSdkVersion/,
    `targetSdk = maxOf(flutter.targetSdkVersion, ${TARGET_SDK})`,
  );

  if (!out.includes('keystorePropertiesFile')) {
    const signingBlock = `
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
`;
    out = out.replace(/android\s*\{/, `${signingBlock}\nandroid {`);
  }

  const releaseSigningSetup = hasKeyProperties
    ? `    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = file(keystoreProperties.getProperty("storeFile"))
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }`
    : `    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }`;

  out = replaceNamedBlock(out, 'buildTypes', releaseSigningSetup);

  return out;
}

export function patchBuildGradleGroovy(source, { hasKeyProperties }) {
  let out = source;

  if (!out.includes('def keystoreProperties = new Properties()')) {
    out = `def keystoreProperties = new Properties()
def keystorePropertiesFile = rootProject.file('key.properties')
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(new FileInputStream(keystorePropertiesFile))
}

${out}`;
  }

  out = out.replace(/namespace\s*=\s*["'][^"']*["']/, `namespace "${APP_ID}"`);
  out = out.replace(/namespace\s+["'][^"']*["']/, `namespace "${APP_ID}"`);
  out = out.replace(
    /applicationId\s+["'][^"']*["']/,
    `applicationId "${APP_ID}"`,
  );
  out = out.replace(
    /compileSdk\s+flutter\.compileSdkVersion/,
    `compileSdk Math.max(flutter.compileSdkVersion, ${TARGET_SDK})`,
  );
  out = out.replace(
    /minSdk\s+flutter\.minSdkVersion/,
    `minSdk Math.max(flutter.minSdkVersion, ${MIN_SDK})`,
  );
  out = out.replace(
    /targetSdk\s+flutter\.targetSdkVersion/,
    `targetSdk Math.max(flutter.targetSdkVersion, ${TARGET_SDK})`,
  );

  const releaseSetup = hasKeyProperties
    ? `    signingConfigs {
        release {
            keyAlias keystoreProperties['keyAlias']
            keyPassword keystoreProperties['keyPassword']
            storeFile file(keystoreProperties['storeFile'])
            storePassword keystoreProperties['storePassword']
        }
    }

    buildTypes {
        release {
            signingConfig signingConfigs.release
            minifyEnabled true
            shrinkResources true
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'
        }
    }`
    : `    buildTypes {
        release {
            signingConfig signingConfigs.debug
            minifyEnabled true
            shrinkResources true
            proguardFiles getDefaultProguardFile('proguard-android-optimize.txt'), 'proguard-rules.pro'
        }
    }`;

  out = replaceNamedBlock(out, 'buildTypes', releaseSetup);

  return out;
}

export function patchAndroidManifest(xml) {
  let out = xml;
  if (!out.includes('xmlns:tools=')) {
    out = out.replace(
      /<manifest\b/,
      '<manifest xmlns:tools="http://schemas.android.com/tools"',
    );
  }

  out = out.replace(
    /android:label="[^"]*"/,
    `android:label="${APP_LABEL}"`,
  );

  if (!out.includes('android:allowBackup=')) {
    out = out.replace(
      /<application\b/,
      '<application\n        android:allowBackup="false"',
    );
  } else {
    out = out.replace(/android:allowBackup="[^"]*"/, 'android:allowBackup="false"');
  }

  if (!out.includes('android.permission.INTERNET')) {
    out = out.replace(
      /<application\b/,
      '<uses-permission android:name="android.permission.INTERNET" />\n    <application',
    );
  }

  if (!out.includes('com.google.android.gms.permission.AD_ID')) {
    out = out.replace(
      /<application\b/,
      '<uses-permission android:name="com.google.android.gms.permission.AD_ID" tools:node="remove" />\n    <application',
    );
  }

  return out;
}

export function configureAndroidProject({
  androidDir,
  keystorePath,
  keystorePassword,
  keyAlias,
  keyPassword,
  requireSigning = false,
}) {
  const hasSigning = Boolean(
    keystorePath && keystorePassword && keyAlias && keyPassword,
  );
  if (requireSigning && !hasSigning) {
    throw new Error(
      'Release signing credentials missing (ANDROID_KEYSTORE_PATH/PASSWORD/ALIAS/KEY_PASSWORD).',
    );
  }

  if (hasSigning) {
    const resolvedKeystore = path.resolve(keystorePath);
    if (!fs.existsSync(resolvedKeystore)) {
      throw new Error(`Keystore file not found at ${resolvedKeystore}`);
    }
    const keyProps = [
      `storePassword=${keystorePassword}`,
      `keyPassword=${keyPassword}`,
      `keyAlias=${keyAlias}`,
      `storeFile=${resolvedKeystore}`,
    ].join('\n');
    fs.writeFileSync(path.join(androidDir, 'key.properties'), `${keyProps}\n`);
  }

  const appDir = path.join(androidDir, 'app');
  fs.writeFileSync(path.join(appDir, 'proguard-rules.pro'), PROGUARD_RULES);

  const rootKtsPath = path.join(androidDir, 'build.gradle.kts');
  const rootGroovyPath = path.join(androidDir, 'build.gradle');
  if (fs.existsSync(rootKtsPath)) {
    const patchedRoot = patchRootBuildGradle(
      fs.readFileSync(rootKtsPath, 'utf8'),
      { isKotlinDsl: true },
    );
    fs.writeFileSync(rootKtsPath, patchedRoot);
  } else if (fs.existsSync(rootGroovyPath)) {
    const patchedRoot = patchRootBuildGradle(
      fs.readFileSync(rootGroovyPath, 'utf8'),
      { isKotlinDsl: false },
    );
    fs.writeFileSync(rootGroovyPath, patchedRoot);
  }

  const ktsPath = path.join(appDir, 'build.gradle.kts');
  const groovyPath = path.join(appDir, 'build.gradle');
  if (fs.existsSync(ktsPath)) {
    const updated = patchBuildGradleKts(fs.readFileSync(ktsPath, 'utf8'), {
      hasKeyProperties: hasSigning,
    });
    fs.writeFileSync(ktsPath, updated);
  } else if (fs.existsSync(groovyPath)) {
    const updated = patchBuildGradleGroovy(fs.readFileSync(groovyPath, 'utf8'), {
      hasKeyProperties: hasSigning,
    });
    fs.writeFileSync(groovyPath, updated);
  } else {
    throw new Error(`No build.gradle.kts or build.gradle found in ${appDir}`);
  }

  const manifestPath = path.join(appDir, 'src/main/AndroidManifest.xml');
  if (!fs.existsSync(manifestPath)) {
    throw new Error(`AndroidManifest.xml not found at ${manifestPath}`);
  }
  const manifest = patchAndroidManifest(fs.readFileSync(manifestPath, 'utf8'));
  fs.writeFileSync(manifestPath, manifest);

  // Adaptive launcher XML & seamless #101010 splash resources
  const resDir = path.join(appDir, 'src/main/res');
  const anyDpiDir = path.join(resDir, 'mipmap-anydpi-v26');
  const valuesDir = path.join(resDir, 'values');
  const valuesNightDir = path.join(resDir, 'values-night');
  const valuesV31Dir = path.join(resDir, 'values-v31');
  const valuesNightV31Dir = path.join(resDir, 'values-night-v31');
  const drawableDir = path.join(resDir, 'drawable');
  const drawableV21Dir = path.join(resDir, 'drawable-v21');

  for (const dir of [
    anyDpiDir,
    valuesDir,
    valuesNightDir,
    valuesV31Dir,
    valuesNightV31Dir,
    drawableDir,
    drawableV21Dir,
  ]) {
    fs.mkdirSync(dir, { recursive: true });
  }

  fs.writeFileSync(
    path.join(valuesDir, 'ic_launcher_background.xml'),
    `<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#101010</color>
    <color name="splash_background">#101010</color>
</resources>
`,
  );

  const adaptiveXml = `<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
</adaptive-icon>
`;
  fs.writeFileSync(path.join(anyDpiDir, 'ic_launcher.xml'), adaptiveXml);
  fs.writeFileSync(path.join(anyDpiDir, 'ic_launcher_round.xml'), adaptiveXml);

  const launchBgXml = `<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/splash_background" />
    <item>
        <bitmap
            android:gravity="center"
            android:src="@drawable/splash_logo" />
    </item>
</layer-list>
`;
  fs.writeFileSync(path.join(drawableDir, 'launch_background.xml'), launchBgXml);
  fs.writeFileSync(path.join(drawableV21Dir, 'launch_background.xml'), launchBgXml);

  const makeLegacyStyles = (normalParent) => `<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="LaunchTheme" parent="@android:style/Theme.Black.NoTitleBar">
        <item name="android:windowBackground">@drawable/launch_background</item>
        <item name="android:statusBarColor">@color/splash_background</item>
        <item name="android:navigationBarColor">@color/splash_background</item>
    </style>
    <style name="NormalTheme" parent="${normalParent}">
        <item name="android:windowBackground">?android:colorBackground</item>
    </style>
</resources>
`;
  fs.writeFileSync(
    path.join(valuesDir, 'styles.xml'),
    makeLegacyStyles('@android:style/Theme.Light.NoTitleBar'),
  );
  fs.writeFileSync(
    path.join(valuesNightDir, 'styles.xml'),
    makeLegacyStyles('@android:style/Theme.Black.NoTitleBar'),
  );

  const makeV31Styles = (normalParent) => `<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="LaunchTheme" parent="@android:style/Theme.Black.NoTitleBar">
        <item name="android:forceDarkAllowed">false</item>
        <item name="android:windowFullscreen">false</item>
        <item name="android:windowDrawsSystemBarBackgrounds">true</item>
        <item name="android:windowLayoutInDisplayCutoutMode">shortEdges</item>
        <item name="android:windowBackground">@drawable/launch_background</item>
        <item name="android:windowSplashScreenBackground">@color/splash_background</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/ic_launcher_foreground</item>
        <item name="android:windowSplashScreenIconBackgroundColor">@color/splash_background</item>
    </style>
    <style name="NormalTheme" parent="${normalParent}">
        <item name="android:windowBackground">?android:colorBackground</item>
    </style>
</resources>
`;
  fs.writeFileSync(
    path.join(valuesV31Dir, 'styles.xml'),
    makeV31Styles('@android:style/Theme.Light.NoTitleBar'),
  );
  fs.writeFileSync(
    path.join(valuesNightV31Dir, 'styles.xml'),
    makeV31Styles('@android:style/Theme.Black.NoTitleBar'),
  );

  return { appId: APP_ID, label: APP_LABEL, signed: hasSigning };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const args = process.argv.slice(2);
  const idx = args.indexOf('--android-dir');
  const androidDir =
    idx >= 0 && args[idx + 1]
      ? path.resolve(args[idx + 1])
      : path.resolve('apps/flutter_app/android');

  const result = configureAndroidProject({
    androidDir,
    keystorePath: process.env.ANDROID_KEYSTORE_PATH,
    keystorePassword: process.env.ANDROID_KEYSTORE_PASSWORD,
    keyAlias: process.env.ANDROID_KEY_ALIAS,
    keyPassword: process.env.ANDROID_KEY_PASSWORD,
    requireSigning: args.includes('--require-signing'),
  });
  console.log('Configured Android project:', JSON.stringify(result));
}
