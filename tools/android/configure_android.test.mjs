import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';

import {
  APP_ID,
  APP_LABEL,
  configureAndroidProject,
} from './configure_android.mjs';

const SAMPLE_KTS = `plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.lpu_notes"
    compileSdk = flutter.compileSdkVersion

    defaultConfig {
        applicationId = "com.example.lpu_notes"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Don't keep debug keys in production!
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
`;

const SAMPLE_MANIFEST = `<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <application
        android:label="lpu_notes"
        android:name="\${applicationName}"
        android:icon="@mipmap/ic_launcher">
        <activity android:name=".MainActivity" android:exported="true" />
    </application>
</manifest>
`;

test('configureAndroidProject sets Play Store ID, SDK levels, ProGuard, Manifest & signing', () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'lpu-android-test-'));
  try {
    const androidDir = path.join(tmp, 'android');
    const appDir = path.join(androidDir, 'app');
    const manifestDir = path.join(appDir, 'src/main');
    fs.mkdirSync(manifestDir, { recursive: true });
    fs.writeFileSync(
      path.join(androidDir, 'build.gradle.kts'),
      `allprojects {\n    repositories {\n        google()\n        mavenCentral()\n    }\n}\nsubprojects {\n    project.evaluationDependsOn(":app")\n}\n`,
    );
    fs.writeFileSync(path.join(appDir, 'build.gradle.kts'), SAMPLE_KTS);
    fs.writeFileSync(path.join(manifestDir, 'AndroidManifest.xml'), SAMPLE_MANIFEST);

    const fakeKeystore = path.join(tmp, 'upload-keystore.jks');
    fs.writeFileSync(fakeKeystore, 'stub-keystore');

    const res = configureAndroidProject({
      androidDir,
      keystorePath: fakeKeystore,
      keystorePassword: 'secret',
      keyAlias: 'upload',
      keyPassword: 'secret',
      requireSigning: true,
    });

    assert.equal(res.appId, APP_ID);
    assert.equal(res.label, APP_LABEL);
    assert.equal(res.signed, true);

    const gradle = fs.readFileSync(path.join(appDir, 'build.gradle.kts'), 'utf8');
    assert.match(gradle, /applicationId = "com\.lpunotes\.lpu_notes"/);
    assert.match(gradle, /maxOf\(flutter\.minSdkVersion, 24\)/);
    assert.match(gradle, /maxOf\(flutter\.targetSdkVersion, 35\)/);
    assert.match(gradle, /signingConfigs\.getByName\("release"\)/);
    assert.match(gradle, /isMinifyEnabled = true/);
    assert.match(gradle, /kotlin \{[\s\S]*JvmTarget\.JVM_17/);
    assert.match(gradle, /flutter \{\s*source = "\.\.\/\.\."/);
    assert.doesNotMatch(gradle, /getByName\("debug"\)/);

    const openBraces = (gradle.match(/\{/g) || []).length;
    const closeBraces = (gradle.match(/\}/g) || []).length;
    assert.equal(openBraces, closeBraces);

    const rootGradle = fs.readFileSync(
      path.join(androidDir, 'build.gradle.kts'),
      'utf8',
    );
    assert.match(rootGradle, /if \(name == "screen_protector"\)/);
    assert.match(rootGradle, /apply\(plugin = "kotlin-android"\)/);
    assert.match(rootGradle, /JvmTarget\.JVM_17/);

    const manifest = fs.readFileSync(
      path.join(manifestDir, 'AndroidManifest.xml'),
      'utf8',
    );
    assert.match(manifest, /xmlns:tools="http:\/\/schemas\.android\.com\/tools"/);
    assert.match(manifest, /android:label="LPU Notes"/);
    assert.match(manifest, /android:allowBackup="false"/);
    assert.match(manifest, /android\.permission\.INTERNET/);
    assert.match(
      manifest,
      /com\.google\.android\.gms\.permission\.AD_ID"\s+tools:node="remove"/,
    );

    assert.ok(fs.existsSync(path.join(androidDir, 'key.properties')));
    assert.ok(fs.existsSync(path.join(appDir, 'proguard-rules.pro')));
    assert.match(
      fs.readFileSync(path.join(appDir, 'proguard-rules.pro'), 'utf8'),
      /-dontwarn com\.google\.android\.play\.core\.\*\*/,
    );
    assert.ok(
      fs.existsSync(
        path.join(manifestDir, 'res/mipmap-anydpi-v26/ic_launcher.xml'),
      ),
    );
    assert.match(
      fs.readFileSync(
        path.join(manifestDir, 'res/values/ic_launcher_background.xml'),
        'utf8',
      ),
      /#101010/,
    );
    assert.match(
      fs.readFileSync(
        path.join(manifestDir, 'res/drawable/launch_background.xml'),
        'utf8',
      ),
      /@drawable\/splash_logo/,
    );
    assert.match(
      fs.readFileSync(
        path.join(manifestDir, 'res/values-v31/styles.xml'),
        'utf8',
      ),
      /windowSplashScreenBackground/,
    );
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});
