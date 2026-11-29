# CineRaju GitHub Update Deployment — সম্পূর্ণ বাংলা গাইড

এই গাইড অনুসরণ করে আপনি শুধুমাত্র PowerShell কমান্ড দিয়েই আপনার **CineRaju Android APK** নতুন ভার্সন **GitHub (`CineRaju-Updates`)**-এ পাবলিশ করতে পারবেন — কোনো ফাইল আলাদা করে ম্যানুয়ালি আপলোড করতে হবে না।

---

## ১. এই ফোল্ডারে PowerShell ওপেন করার নিয়ম

1. আপনার কম্পিউটারে এই ফোল্ডারটি ওপেন করুন:
   `C:\xampp\htdocs\CineZone\CineRaju-GitHub-Deployment`
2. ফোল্ডারের খালি জায়গায় **Right-Click** করে **Open in Terminal** (অথবা উপরের Address Bar-এ `powershell` লিখে **Enter**) চাপুন।
3. অথবা PowerShell খুলে নিচের কমান্ডটি দিন:
   ```powershell
   cd "C:\xampp\htdocs\CineZone\CineRaju-GitHub-Deployment"
   ```

---

## ২. Git এবং GitHub CLI (gh) ইনস্টল করা

প্রথমে চেক করুন আপনার পিসিতে Git ও GitHub CLI ইনস্টল আছে কিনা:

```powershell
.\requirements-check.ps1
```

যদি **Git** না থাকে, এই কমান্ড দিন:
```powershell
winget install --id Git.Git -e --source winget
```

যদি **GitHub CLI (`gh`)** না থাকে, এই কমান্ড দিন:
```powershell
winget install --id GitHub.cli -e --source winget
```

> ইনস্টল শেষ হলে PowerShell বন্ধ করে আবার নতুন করে ওপেন করুন।

---

## ৩. GitHub লগইন ও রিপোজিটরি কানেক্ট করা (একবারই করতে হবে)

আপনার `CineRaju-Updates` রিপোজিটরিটি **Public** আছে কিনা নিশ্চিত হয়ে নিচের কমান্ডটি রান করুন:

```powershell
.\setup-github.ps1
```

কমান্ডটি রান করলে:
1. ব্রাউজারে নিরাপদ GitHub লগইন পেজ ওপেন হবে (কোনো টোকেন ফাইলে পেস্ট করতে হবে না)।
2. আপনার **GitHub Username** চাইবে — লিখে **Enter** চাপুন।
3. স্ক্রিপ্টটি অটোমেটিক আপনার `CineRaju-Updates` রিপোজিটরি চেক করে কানেক্ট করে দেবে।

---

## ৪. প্রথমবার অথবা নতুন APK আপডেট পাবলিশ করা

নতুন `CineRaju.apk` তৈরি হওয়ার পর শুধু এই একটি কমান্ড রান করুন:

```powershell
.\publish-update.ps1
```

স্ক্রিপ্টটি ধাপে ধাপে নিচের তথ্যগুলো চাইবে:
1. **APK File Path:** সরাসরি **Enter** চাপলেই `CineRaju-Android\output\CineRaju.apk` সিলেক্ট হয়ে যাবে।
2. **Version Name:** যেমন `1.0.1` বা `1.1.0`।
3. **Version Code:** আগের ভার্সনের চেয়ে বড় সংখ্যা দিন (যেমন `2`, `3`, `4`)।
4. **Minimum Supported Version Code:** যে ভার্সনের নিচের ইউজারদের জন্য আপডেট বাধ্যতামূলক হবে (যেমন `1` বা `2`)।
5. **Mandatory Update:** বাধ্যতামূলক আপডেট করতে চাইলে `y`, ঐচ্ছিক হলে `n` দিন।
6. **Release Notes:** প্রতিটি নতুন ফিচার এক লাইনে লিখে Enter দিন, শেষ হলে খালি লাইনে Enter দিন।

এরপর স্ক্রিপ্টটি নিজেই:
- APK-এর **SHA-256** চেকসাম বের করবে
- আগের `app-version.json` এর ব্যাকআপ `logs/` ফোল্ডারে রাখবে
- **GitHub Release** তৈরি করে APK আপলোড করবে
- `app-version.json` আপডেট করে `main` ব্রাঞ্চে Push করবে
- পাবলিক JSON ও APK ডাউনলোড লিংক কাজ করছে কিনা যাচাই করে দেখাবে!

> কোনো কিছু আপলোড না করে শুধু টেস্ট করতে চাইলে রান করুন:
> ```powershell
> .\publish-update.ps1 -DryRun
> ```

---

## ৫. শুধু `app-version.json` পরিবর্তন করতে চাইলে (APK ছাড়া)

যদি শুধু Mandatory চালু/বন্ধ বা Release Notes পরিবর্তন করতে চান:

```powershell
.\update-manifest.ps1
```

---

## ৬. JSON এবং APK লিংক যাচাই করা

পাবলিশ শেষে নিচের লিংকটি ব্রাউজারে ওপেন করে দেখুন:
```text
https://raw.githubusercontent.com/আপনার_ইউজারনেম/CineRaju-Updates/main/app-version.json
```
এখানে নতুন `latest_version_code`, `latest_version_name`, `sha256` এবং `apk_url` দেখতে পাবেন।

---

## ৭. সাধারণ সমস্যার সমাধান (Troubleshooting)

- **Error: "running scripts is disabled on this system"**
  PowerShell-এ নিচের কমান্ডটি একবার চালান, তারপর আবার স্ক্রিপ্ট রান করুন:
  ```powershell
  Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
  ```
- **Error: "Repository not found"**
  নিশ্চিত করুন আপনার GitHub অ্যাকাউন্টে `CineRaju-Updates` নামের রিপোজিটরিটি **Public** হিসেবে তৈরি আছে।
- **Raw JSON পুরনো ভার্সন দেখাচ্ছে:**
  GitHub Raw CDN ক্যাশ আপডেট হতে ৩০–৬০ সেকেন্ড সময় নিতে পারে। ১ মিনিট পর রিফ্রেশ করুন।
- **APK আপলোড ফেইল হলে:**
  চিন্তা নেই — স্ক্রিপ্টটি অটোমেটিক রোলব্যাক করে আগের `app-version.json` নিরাপদে ফিরিয়ে দেয়।
