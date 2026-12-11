#!/usr/bin/env python3
"""Sets up the generated Flutter android/ and ios/ folders for dietO (run in CI after `flutter create`).
Same app IDs as the current store apps (health.dieto.app), so the Flutter app ships as an update.
Usage: python3 scripts/flutter-patch.py android|ios   (from the repo root)"""
import os, re, sys, shutil, plistlib, glob

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
F = os.path.join(ROOT, 'flutter_app')
APP_ID = 'health.dieto.app'


def rw(path, fn):
    s = open(path).read(); n = fn(s)
    if n != s: open(path, 'w').write(n)


def android():
    a = os.path.join(F, 'android')
    gradle = os.path.join(a, 'app', 'build.gradle.kts')
    def g(s):
        s = re.sub(r'applicationId = "[^"]+"', f'applicationId = "{APP_ID}"', s)
        s = re.sub(r'minSdk = [^\n]+', 'minSdk = 24', s)
        if 'create("release")' not in s:
            s = s.replace('    buildTypes {', '''    signingConfigs {
        create("release") {
            val ks = System.getenv("DIETO_KEYSTORE")
            if (!ks.isNullOrEmpty()) {
                storeFile = file(ks)
                storePassword = System.getenv("DIETO_KS_PASS")
                keyAlias = System.getenv("DIETO_KEY_ALIAS")
                keyPassword = System.getenv("DIETO_KEY_PASS")
            }
        }
    }

    buildTypes {''', 1)
            s = s.replace('signingConfig = signingConfigs.getByName("debug")',
                          'signingConfig = if (System.getenv("DIETO_KEYSTORE").isNullOrEmpty()) signingConfigs.getByName("debug") else signingConfigs.getByName("release")')
        if os.path.exists(os.path.join(a, 'app', 'google-services.json')) and 'com.google.gms.google-services' not in s:
            s = re.sub(r'(plugins \{\n)', r'\1    id("com.google.gms.google-services")\n', s, count=1)
        return s
    rw(gradle, g)
    settings = os.path.join(a, 'settings.gradle.kts')
    if os.path.exists(os.path.join(a, 'app', 'google-services.json')):
        rw(settings, lambda s: s if 'google-services' in s else re.sub(r'(\n\s*id\("com.android.application"\)[^\n]*\n)', r'\1    id("com.google.gms.google-services") version "4.4.2" apply false\n', s, count=1))
    man = os.path.join(a, 'app', 'src', 'main', 'AndroidManifest.xml')
    def m(s):
        if 'android.permission.INTERNET' not in s:
            s = s.replace('<application', '<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <application', 1)
        s = re.sub(r'android:label="[^"]*"', 'android:label="dietO"', s)
        return s
    rw(man, m)
    # the current app's launcher icons
    res_from = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res'); res_to = os.path.join(a, 'app', 'src', 'main', 'res')
    for d in glob.glob(os.path.join(res_from, 'mipmap-*')):
        dst = os.path.join(res_to, os.path.basename(d)); shutil.rmtree(dst, ignore_errors=True); shutil.copytree(d, dst)
    os.makedirs(os.path.join(res_to, 'values'), exist_ok=True)
    shutil.copy(os.path.join(res_from, 'values', 'ic_launcher_background.xml'), os.path.join(res_to, 'values', 'ic_launcher_background.xml'))
    print('android patched')


def ios():
    r = os.path.join(F, 'ios', 'Runner')
    p = os.path.join(r, 'Info.plist')
    with open(p, 'rb') as f: info = plistlib.load(f)
    info.update({
        'CFBundleDisplayName': 'dietO', 'CFBundleName': 'dietO',
        'NSCameraUsageDescription': 'dietO uses the camera so you can share photos of your meals with your dietician.',
        'NSPhotoLibraryUsageDescription': 'dietO uses your photos so you can share pictures of your meals with your dietician.',
        'UIBackgroundModes': ['remote-notification'],
        'ITSAppUsesNonExemptEncryption': False,
        'FirebaseAppDelegateProxyEnabled': True,
    })
    with open(p, 'wb') as f: plistlib.dump(info, f)
    with open(os.path.join(r, 'Runner.entitlements'), 'wb') as f: plistlib.dump({'aps-environment': 'production'}, f)
    pbx = os.path.join(F, 'ios', 'Runner.xcodeproj', 'project.pbxproj')
    def x(s):
        s = re.sub(r'PRODUCT_BUNDLE_IDENTIFIER = [A-Za-z0-9.]+\.dieto;', f'PRODUCT_BUNDLE_IDENTIFIER = {APP_ID};', s)
        s = re.sub(r'PRODUCT_BUNDLE_IDENTIFIER = [A-Za-z0-9.]+\.dieto\.RunnerTests;', f'PRODUCT_BUNDLE_IDENTIFIER = {APP_ID}.RunnerTests;', s)
        s = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 15.0;', s)
        if 'Runner/Runner.entitlements' not in s:
            s = s.replace(f'PRODUCT_BUNDLE_IDENTIFIER = {APP_ID};', f'PRODUCT_BUNDLE_IDENTIFIER = {APP_ID};\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;')
        return s
    rw(pbx, x)
    # the current app's icon
    src = os.path.join(ROOT, 'ios', 'App', 'App', 'Assets.xcassets', 'AppIcon.appiconset')
    dst = os.path.join(r, 'Assets.xcassets', 'AppIcon.appiconset')
    shutil.rmtree(dst, ignore_errors=True); shutil.copytree(src, dst)
    print('ios patched')


if __name__ == '__main__':
    {'android': android, 'ios': ios}[sys.argv[1]]()
