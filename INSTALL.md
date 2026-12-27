# Install Linen

You must have an iPhone 4, iPhone 4S or iPhone 5 with iOS 6 and a jailbreak. There are three ways to install a package. The first one is the best, because Cydia then also finds updates.

## 1. With Cydia

1. Open Cydia. Touch **Sources**, **Edit**, **Add**.
2. Type `https://alastrantia.github.io/linen/` and touch **Add Source**.
3. Open the source, select a package, and touch **Install**.

**Cydia shows an error about a certificate.** The root certificates of iOS 6 are too old for GitHub. Open `http://tlsroot.litten.ca` in Safari on the phone, and install the certificates from this page. Then add the source again.

## 2. With a .deb file

Use this way if you have SSH on the phone. The files are in the [debs](docs/debs) folder.

```sh
scp dev.alass.airpods_*.deb root@PHONE:/tmp/
ssh root@PHONE 'dpkg -i /tmp/dev.alass.airpods_*.deb'
```

Replace `PHONE` with the address of your phone. The tweaks need **Cydia Substrate**. Install it with Cydia first.

## 3. With an .ipa file (only Tonearm and Parley)

Use this way if you want to install the app from a computer. The files are in the [apps](docs/apps) folder.

1. Install [AppSync Unified](https://github.com/akemin-dayo/AppSync) on the phone. Without it, iOS does not accept the app.
2. Install the .ipa file with a program such as Sideloadly or `ideviceinstaller`.

Do not install the same app in two ways. The two copies do not share their data.

## Remove a package

Open Cydia, touch **Installed**, select the package, and touch **Modify**, **Remove**. All packages leave the files of iOS as they are. After you remove a tweak, iOS is as it was before.
