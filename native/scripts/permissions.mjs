import { readFile, writeFile } from 'node:fs/promises';
async function patch(path, transform) { let text; try { text = await readFile(path, 'utf8'); } catch (e) { if (e.code === 'ENOENT') return; throw e; } await writeFile(path, transform(text)); }
await patch('android/app/src/main/AndroidManifest.xml', text => {
  for (const name of ['ACCESS_COARSE_LOCATION', 'ACCESS_FINE_LOCATION']) if (!text.includes(`android.permission.${name}`)) text = text.replace(/(\s*<application\b)/, `\n    <uses-permission android:name="android.permission.${name}" />\n$1`);
  return text;
});
await patch('ios/App/App/Info.plist', text => {
  for (const key of ['NSLocationWhenInUseUsageDescription', 'NSLocationAlwaysAndWhenInUseUsageDescription']) if (!text.includes(key)) text = text.replace('</dict>\n</plist>', `\t<key>${key}</key>\n\t<string>SwiftShop uses your location to choose delivery and ride pickup points.</string>\n</dict>\n</plist>`);
  return text;
});
await patch('ios/App/App/Info.plist', text => text.includes('NSCameraUsageDescription') ? text : text.replace('</dict>\n</plist>', '\t<key>NSCameraUsageDescription</key>\n\t<string>SwiftShop uses your camera only when you scan a SwiftPay or order QR code.</string>\n</dict>\n</plist>'));
console.log('Location and QR camera permission descriptions configured.');
