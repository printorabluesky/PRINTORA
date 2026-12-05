# Run this script ONLY if you later install Flutter locally on your PC.
# It generates the Windows and Android platform folders and applies the Android TV manifest.

flutter config --enable-windows-desktop
flutter create --platforms=windows,android --project-name tapo_cam_viewer --org com.tapocam .

if (Test-Path ".git") {
    git checkout -- .
}
Remove-Item -ErrorAction SilentlyContinue test/widget_test.dart

New-Item -ItemType Directory -Force -Path "android\app\src\main\res\drawable" | Out-Null
Copy-Item -Force "config\android\AndroidManifest.xml" "android\app\src\main\AndroidManifest.xml"
Copy-Item -Force "config\android\tv_banner.xml" "android\app\src\main\res\drawable\tv_banner.xml"

flutter pub get
Write-Host "Platform setup complete! Run 'flutter run -d windows' or 'flutter build apk --release'." -ForegroundColor Green
