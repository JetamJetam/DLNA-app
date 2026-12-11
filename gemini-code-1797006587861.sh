cat << 'EOF' > setup_and_build.sh
#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="${PWD}/denon-dlna-bridge"
rm -rf "$PROJECT_DIR"
mkdir -p "$PROJECT_DIR/app/src/main/java/com/example/denondlnabridge"
mkdir -p "$PROJECT_DIR/app/src/main/res/values"
mkdir -p "$PROJECT_DIR/gradle/wrapper"

echo "==> 1. Nastavenie Android SDK (ak chýba)"
export ANDROID_HOME="${ANDROID_HOME:-/opt/android-sdk}"
export ANDROID_SDK_ROOT="$ANDROID_HOME"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"

if [ ! -d "$ANDROID_HOME/platforms" ] || [ -z "$(ls -A "$ANDROID_HOME/platforms" 2>/dev/null || true)" ]; then
  sudo mkdir -p "$ANDROID_HOME/cmdline-tools"
  CMDLINE_ZIP="/tmp/commandlinetools.zip"
  curl -fsSL "https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip" -o "$CMDLINE_ZIP"
  sudo unzip -q -o "$CMDLINE_ZIP" -d "$ANDROID_HOME/cmdline-tools"
  sudo mv "$ANDROID_HOME/cmdline-tools/cmdline-tools" "$ANDROID_HOME/cmdline-tools/latest"
  yes | sudo sdkmanager --licenses >/dev/null
  sudo sdkmanager "platform-tools" "platforms;android-34" "build-tools;34.0.0" >/dev/null
fi

echo "==> 2. Vytvorenie Gradle súborov"
cat << 'GRD' > "$PROJECT_DIR/settings.gradle.kts"
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "DenonDlnaBridge"
include(":app")
GRD

cat << 'GRD' > "$PROJECT_DIR/build.gradle.kts"
plugins {
    id("com.android.application") version "8.5.2" apply false
    id("org.jetbrains.kotlin.android") version "1.9.24" apply false
}
GRD

cat << 'GRD' > "$PROJECT_DIR/gradle.properties"
org.gradle.jvmargs=-Xmx3g -Dfile.encoding=UTF-8
android.useAndroidX=true
kotlin.code.style=official
GRD

cat << 'GRD' > "$PROJECT_DIR/gradle/wrapper/gradle-wrapper.properties"
distributionBase=GRADLE_USER_HOME
distributionPath=wrapper/dists
distributionUrl=https\://services.gradle.org/distributions/gradle-8.7-bin.zip
zipStoreBase=GRADLE_USER_HOME
zipStorePath=wrapper/dists
GRD

cat << 'GRD' > "$PROJECT_DIR/gradlew"
#!/usr/bin/env sh
set -eu
GRADLE_VERSION="8.7"
GRADLE_ZIP="/tmp/gradle-${GRADLE_VERSION}-bin.zip"
GRADLE_DIR="/tmp/gradle-${GRADLE_VERSION}"
if [ ! -x "${GRADLE_DIR}/bin/gradle" ]; then
  curl -fsSL "https://services.gradle.org/distributions/gradle-${GRADLE_VERSION}-bin.zip" -o "$GRADLE_ZIP"
  unzip -q -o "$GRADLE_ZIP" -d /tmp
fi
exec "${GRADLE_DIR}/bin/gradle" "$@"
GRD
chmod +x "$PROJECT_DIR/gradlew"

cat << 'GRD' > "$PROJECT_DIR/app/build.gradle.kts"
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.example.denondlnabridge"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.example.denondlnabridge"
        minSdk = 29
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
    buildFeatures {
        compose = true
    }
    composeOptions {
        kotlinCompilerExtensionVersion = "1.5.14"
    }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2024.06.00"))
    implementation("androidx.activity:activity-compose:1.9.0")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
}
GRD

echo "==> 3. Manifest a zdroje"
cat << 'XML' > "$PROJECT_DIR/app/src/main/AndroidManifest.xml"
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
    <uses-permission android:name="android.permission.ACCESS_WIFI_STATE" />
    <uses-permission android:name="android.permission.CHANGE_WIFI_MULTICAST_STATE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />

    <application
        android:label="Denon DLNA Bridge"
        android:usesCleartextTraffic="true"
        android:theme="@android:style/Theme.Material.Light.NoActionBar">

        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <service
            android:name=".AudioBridgeService"
            android:exported="false"
            android:foregroundServiceType="mediaProjection|mediaPlayback" />
    </application>
</manifest>
XML

cat << 'XML' > "$PROJECT_DIR/app/src/main/res/values/strings.xml"
<resources>
    <string name="app_name">Denon DLNA Bridge</string>
</resources>
XML

echo "==> 4. Kotlin zdrojové súbory"
PKG="$PROJECT_DIR/app/src/main/java/com/example/denondlnabridge"

cat << 'KT' > "$PKG/Models.kt"
package com.example.denondlnabridge

enum class StreamQuality(
    val label: String,
    val sampleRate: Int,
    val mimeType: String,
    val extension: String,
    val bitrateKbps: Int? = null
) {
    LOW_MP3("Nízka (MP3 128 kbps)", 44100, "audio/mpeg", "mp3", 128),
    BALANCED_AAC("Stredná (AAC 256 kbps)", 44100, "audio/mp4", "m4a", 256),
    LOSSLESS_PCM("Hi-Fi (WAV PCM 16-bit/44.1kHz)", 44100, "audio/wav", "wav", null),
    HIRES_PCM("Studio (WAV PCM 16-bit/48kHz)", 48000, "audio/wav", "wav", null)
}

data class DlnaDevice(
    val friendlyName: String,
    val locationUrl: String,
    val avTransportControlUrl: String
)
KT

cat << 'KT' > "$PKG/DlnaDiscovery.kt"
package com.example.denondlnabridge

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.net.DatagramPacket
import java.net.InetAddress
import java.net.MulticastSocket
import java.net.URL

object DlnaDiscovery {
    private const val SSDP_IP = "239.255.255.250"
    private const val SSDP_PORT = 1900

    suspend fun discoverRenderers(timeoutMs: Int = 3500): List<DlnaDevice> = withContext(Dispatchers.IO) {
        val found = linkedMapOf<String, DlnaDevice>()
        val searchMsg = (
            "M-SEARCH * HTTP/1.1\r\n" +
            "HOST: $SSDP_IP:$SSDP_PORT\r\n" +
            "MAN: \"ssdp:discover\"\r\n" +
            "MX: 2\r\n" +
            "ST: urn:schemas-upnp-org:device:MediaRenderer:1\r\n\r\n"
        ).toByteArray()

        MulticastSocket().use { socket ->
            socket.soTimeout = 700
            val group = InetAddress.getByName(SSDP_IP)
            socket.send(DatagramPacket(searchMsg, searchMsg.size, group, SSDP_PORT))

            val start = System.currentTimeMillis()
            val buf = ByteArray(2048)
            while (System.currentTimeMillis() - start < timeoutMs) {
                try {
                    val packet = DatagramPacket(buf, buf.size)
                    socket.receive(packet)
                    val resp = String(packet.data, 0, packet.length)
                    val location = Regex("(?im)^LOCATION:\\s*(.+)$").find(resp)?.groupValues?.get(1)?.trim()
                    if (location != null && !found.containsKey(location)) {
                        parseDeviceDescription(location)?.let { found[location] = it }
                    }
                } catch (_: Exception) {
                }
            }
        }
        found.values.sortedByDescending { it.friendlyName.contains("Denon", ignoreCase = true) }
    }

    private fun parseDeviceDescription(locationUrl: String): DlnaDevice? {
        return try {
            val xml = URL(locationUrl).openStream().bufferedReader().use { it.readText() }
            val friendlyName = Regex("<friendlyName>(.*?)</friendlyName>", RegexOption.DOT_MATCHES_ALL)
                .find(xml)?.groupValues?.get(1)?.trim() ?: return null
            val controlRel = Regex(
                "<serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType>.*?<controlURL>(.*?)</controlURL>",
                RegexOption.DOT_MATCHES_ALL
            ).find(xml)?.groupValues?.get(1)?.trim() ?: return null

            val base = URL(locationUrl)
            val controlUrl = URL(base, controlRel).toString()
            DlnaDevice(friendlyName, locationUrl, controlUrl)
        } catch (_: Exception) {
            null
        }
    }
}
KT

cat << 'KT' > "$PKG/UpnpRendererClient.kt"
package com.example.denondlnabridge

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL

object UpnpRendererClient {

    suspend fun setUriAndPlay(device: DlnaDevice, streamUrl: String, mimeType: String) = withContext(Dispatchers.IO) {
        val meta = "&lt;DIDL-Lite xmlns=\"urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/\" " +
            "xmlns:dc=\"http://purl.org/dc/elements/1.1/\" " +
            "xmlns:upnp=\"urn:schemas-upnp-org:metadata-1-0/upnp/\"&gt;" +
            "&lt;item id=\"0\" parentID=\"-1\" restricted=\"1\"&gt;" +
            "&lt;dc:title&gt;Android System Audio&lt;/dc:title&gt;" +
            "&lt;upnp:class&gt;object.item.audioItem.audioBroadcast&lt;/upnp:class&gt;" +
            "&lt;res protocolInfo=\"http-get:*:$mimeType:*\"&gt;$streamUrl&lt;/res&gt;" +
            "&lt;/item&gt;&lt;/DIDL-Lite&gt;"

        val setUriBody = """
            <?xml version="1.0" encoding="utf-8"?>
            <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
              <s:Body>
                <u:SetAVTransportURI xmlns:u="urn:schemas-upnp-org:service:AVTransport:1">
                  <InstanceID>0</InstanceID>
                  <CurrentURI>$streamUrl</CurrentURI>
                  <CurrentURIMetaData>$meta</CurrentURIMetaData>
                </u:SetAVTransportURI>
              </s:Body>
            </s:Envelope>
        """.trimIndent()

        val playBody = """
            <?xml version="1.0" encoding="utf-8"?>
            <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
              <s:Body>
                <u:Play xmlns:u="urn:schemas-upnp-org:service:AVTransport:1">
                  <InstanceID>0</InstanceID>
                  <Speed>1</Speed>
                </u:Play>
              </s:Body>
            </s:Envelope>
        """.trimIndent()

        sendSoap(device.avTransportControlUrl, "SetAVTransportURI", setUriBody)
        sendSoap(device.avTransportControlUrl, "Play", playBody)
    }

    suspend fun stop(device: DlnaDevice) = withContext(Dispatchers.IO) {
        val stopBody = """
            <?xml version="1.0" encoding="utf-8"?>
            <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="