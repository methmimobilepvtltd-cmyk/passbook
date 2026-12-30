# Methmi Mobile – ගෙවීම් පොත: සෙටප් කරන හැටි

ෆයිල් 3යි: `setup.sql` (database), `config.js` (සම්බන්ධතාවය), `index.html` (ඇප් එක).

## මුලින්ම: PC එකේ ටෙස්ට් කරන්න

`local-test.html` ඩබල් ක්ලික් කරලා Chrome එකෙන් ඕපන් කරන්න. Supabase ඕනේ නැහැ. ඒකේ තියෙන්නේ බොරු දත්ත විතරයි. **මේ ෆයිල් එක GitHub එකට upload කරන්න එපා.**

## 1. Supabase

1. supabase.com එකේ **අලුත් project එකක්** හදන්න. දැනට live තියෙන ඇප්වල project එක පාවිච්චි කරන්න එපා. (එහෙම දැම්මොත් සහ ඒකේ එකම නමින් tables තිබුණොත්, script එක කිසිම දෙයක් වෙනස් නොකර නවතිනවා.)
2. **SQL Editor > New query**: `setup.sql` එකේ තියෙන ඔක්කොම paste කරලා **Run** ඔබන්න.
3. **Authentication > Sign In / Providers**: "Allow new users to sign up" **off** කරන්න.
4. **Authentication > Users > Add user > Create new user**: ඔයාගේ ඊමේල් එකයි මුරපදයක් දාන්න. "Auto Confirm User" tick කරන්න.
5. ඔයාව ඇඩ්මින් කරන්න SQL Editor එකේ මේක Run කරන්න (ඊමේල් එක වෙනස් කරලා):

```sql
update public.profiles
set role = 'admin', active = true, assigned_branch = 'Mutur', full_name = 'Rukantha Gomas'
where email = 'ඔයාගේ-ඊමේල්-එක';
```

"1 row" කියලා ආවේ නැත්නම් ඊමේල් එක වැරදියි. ඊමේල් එක simple අකුරින් ගහන්න.

## 2. config.js

Supabase **Project Settings > API Keys** වලින් Project URL එකයි **Publishable** (හෝ anon) key එකයි අරගෙන `config.js` එකට දාන්න.
**secret / service_role key එක කවදාවත් මේකට දාන්න එපා.**

## 3. GitHub Pages

1. **අලුත් repo එකක්** හදන්න (උදා: `passbook`). `UPLOAD TO GITHUB` ෆෝල්ඩර් එකේ තියෙන ෆයිල් 6ම upload කරන්න.
2. **Settings > Pages > Deploy from a branch > main** තෝරලා Save කරන්න.
3. ටික වෙලාවකින් `https://<ඔයාගේ-නම>.github.io/passbook/` එකෙන් ඇප් එක ඕපන් වෙනවා.

**ස්ටිකර් ප්‍රින්ට් කරන්න කලින් ලිපිනය තීරණය කරන්න.** QR එක ඇතුළේ තියෙන්නේ මේ ලිපිනය. පස්සේ repo නම හෝ domain එක මාරු කළොත් ප්‍රින්ට් කරපු ස්ටිකර් වැඩ කරන්නේ නැහැ.

## 4. ස්ටාෆ් එකතු කරන හැටි

1. Supabase එකේ **Authentication > Users > Add user** වලින් ලොගින් එක හදන්න.
2. ඇප් එකේ **Staff** ටැබ් එකට ගිහින් නම, ශාඛාව දාලා "Can log in" tick කරලා Save කරන්න.

කෙනෙක් අයින් වුණාම "Can log in" tick එක අයින් කරන්න. එයාගේ පරණ ගෙවීම් සටහන් එහෙමම තියෙනවා.

## 5. ටෙස්ට් කරන්න

1. බොරු කස්ටමර් කෙනෙක් දාලා ගෙවීමක් එකතු කරන්න.
2. ලොග් වෙලා නැති ෆෝන් එකකින් QR එක ස්කෑන් කරන්න: විස්තර බලන්න විතරක් පුළුවන් වෙන්න ඕනේ.
3. ස්ටිකර් එකක් ප්‍රින්ට් කරලා ස්කෑන් කරලා බලන්න. ප්‍රින්ටර් සෙටින්ග්ස් වල කඩදාසි සයිස් එක ස්ටිකර් එකට සමාන කරලා, Margins "None" දාන්න.

## ලෝන් කාලය සහ ඉවර කිරීම

- කස්ටමර් දාද්දී ලෝන් කාලය තෝරන්න: මාස 3, 6, 9, 12, 15, 18, 24.
- දැනටමත් වාරික ගෙවපු පරණ ලෝන් එකක් නම් "අදට කලින් ගෙවලා තියෙන වාරික ගණන" දාන්න.
- Paid ගෙවීම්වල එකතුව මුළු ගාණට (මාසික වාරිකය x මාස ගණන) ආවම ලෝන් එක ඉබේම වැහිලා QR එක නවතිනවා. සටහන් "Finished loans" එකේ තියෙනවා.
- කලින් ඉවර කරනවා නම් "Finish loan early" ඔබලා settlement ගාණයි reference අංකයයි දාන්න.
- වැරදිලා වැහුණොත් ඇඩ්මින්ට "Reopen loan" ඔබන්න පුළුවන්. ඊට පස්සේ ඒ ලෝන් එක ඉබේ වැහෙන්නේ නැහැ, "Finish loan early" වලින් වහන්න ඕනේ.

## ශාඛා සහ install කිරීම

- **ශාඛා:** Staff ටැබ් එකේ "Branches" වලින් අලුත් ශාඛා එකතු කරන්න, පාවිච්චි නොකරන ඒවා off කරන්න පුළුවන්.
- **Android:** ලින්ක් එක Chrome එකෙන් ඕපන් කරලා "Install app" ඔබන්න.
- **PC:** Chrome හෝ Edge එකෙන් ඕපන් කරලා "Install app" ඔබන්න.
- **iPhone:** Safari එකෙන් ඕපන් කරලා Share > "Add to Home Screen".

## දැනගන්න

- ස්ටාෆ් කෙනා ලොග් වෙලා ඉන්න **බ්‍රව්සර් එකෙන්ම** QR ලින්ක් එක ඕපන් වෙන්න ඕනේ. ෆෝන් කැමරාව වෙන බ්‍රව්සර් එකක් ඕපන් කරනවා නම් ඇප් එකේ "Scan QR" පාවිච්චි කරන්න.
- වැරදි ගෙවීමක් මකන්න බැහැ. ඇඩ්මින්ට හේතුවක් දාලා "Cancel payment" කරන්න පුළුවන්; සටහන ඉතුරු වෙනවා.
- ස්ටිකර් එකක් නැති වුණොත් ඇඩ්මින්ට "Replace QR" ඔබන්න පුළුවන්. පරණ එක එවෙලේම නවතිනවා.
- `index.html` අලුත් කළොත් `config.js` සහ database එක වෙනස් වෙන්නේ නැහැ.
