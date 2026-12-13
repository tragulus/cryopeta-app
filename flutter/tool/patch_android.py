#!/usr/bin/env python3
"""Sesudah `flutter create`: pasang manifest, MainActivity, ikon, dan tanda tangan rilis CryoPeta.

Tanda tangan rilis memakai variabel lingkungan CRYOPETA_KEYSTORE_FILE, CRYOPETA_KEYSTORE_PASSWORD,
CRYOPETA_KEY_ALIAS (diisi dari GitHub Secrets di CI). Tanpa itu, rilis ditandatangani kunci debug (APK uji).
"""
import pathlib, re, shutil, sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.').resolve()
src = root / 'android-src'
app = root / 'android' / 'app'
main = app / 'src' / 'main'

shutil.copy(src / 'AndroidManifest.xml', main / 'AndroidManifest.xml')
kt = main / 'kotlin'
for f in kt.rglob('MainActivity.*'):
    f.unlink()
dst = kt / 'id' / 'tragulus' / 'cryopeta'
dst.mkdir(parents=True, exist_ok=True)
shutil.copy(src / 'kotlin' / 'MainActivity.kt', dst / 'MainActivity.kt')
shutil.copytree(src / 'res', main / 'res', dirs_exist_ok=True)

g = app / 'build.gradle.kts'
if not g.exists():
    sys.exit('build.gradle.kts tidak ditemukan')
t = g.read_text()
t = re.sub(r'applicationId\s*=\s*"[^"]*"', 'applicationId = "id.tragulus.cryopeta"', t)
t = re.sub(r'namespace\s*=\s*"[^"]*"', 'namespace = "id.tragulus.cryopeta"', t)
t = re.sub(r'minSdk\s*=\s*[^\n]+', 'minSdk = 24', t)
sign = '''
    signingConfigs {
        create("rilis") {
            val ks = System.getenv("CRYOPETA_KEYSTORE_FILE")
            if (ks != null && ks.isNotEmpty()) {
                storeFile = file(ks)
                storeType = "PKCS12"
                storePassword = System.getenv("CRYOPETA_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("CRYOPETA_KEY_ALIAS")
                keyPassword = System.getenv("CRYOPETA_KEYSTORE_PASSWORD")
            }
        }
    }
'''
if 'create("rilis")' not in t:
    t = t.replace('    buildTypes {', sign + '\n    buildTypes {', 1)
t = re.sub(r'signingConfig\s*=\s*signingConfigs\.getByName\("debug"\)',
           'signingConfig = if (System.getenv("CRYOPETA_KEYSTORE_FILE").isNullOrEmpty()) signingConfigs.getByName("debug") else signingConfigs.getByName("rilis")',
           t)
if 'getByName("rilis")' not in t:
    sys.exit('Gagal memasang tanda tangan rilis di build.gradle.kts:\n' + t)
# Android Lint crash di CI (LintDriver handleDetectorError) menggagalkan assembleRelease;
# matikan lint khusus build rilis, pola yang sama seperti Notula.
lint = '''
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
'''
if 'checkReleaseBuilds' not in t:
    t = t.replace('    buildTypes {', lint + '\n    buildTypes {', 1)
g.write_text(t)
for w in (root / 'test').glob('widget_test.dart'):
    w.unlink()
print('Android CryoPeta terpasang')
