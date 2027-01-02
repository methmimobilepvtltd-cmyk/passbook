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
3. (Default 30 x 20 mm; 38 x 28 mm එකත් තියෙනවා.) ස්ටිකර් එකක් ප්‍රින්ට් කරලා ස්කෑන් කරලා බලන්න. ප්‍රින්ටර් සෙටින්ග්ස් වල කඩදාසි සයිස් එක ස්ටිකර් එකට සමාන කරලා, Margins "None" දාන්න.

## ලෝන් කාලය සහ ඉවර කිරීම

- කස්ටමර් දාද්දී ලෝන් කාලය තෝරන්න: මාස 3, 6, 9, 12, 15, 18, 24.
- දැනටමත් වාරික ගෙවපු පරණ ලෝන් එකක් නම් "අදට කලින් ගෙවලා තියෙන වාරික ගණන" දාන්න.
- Paid ගෙවීම්වල එකතුව මුළු ගාණට (මාසික වාරිකය x මාස ගණන) ආවම ලෝන් එක ඉබේම වැහිලා QR එක නවතිනවා. සටහන් "Finished loans" එකේ තියෙනවා.
- කලින් ඉවර කරනවා නම් "Finish loan early" ඔබලා settlement ගාණයි reference අංකයයි දාන්න.
- වැරදිලා වැහුණොත් ඇඩ්මින්ට "Reopen loan" ඔබන්න පුළුවන්. ඊට පස්සේ ඒ ලෝන් එක ඉබේ වැහෙන්නේ නැහැ, "Finish loan early" වලින් වහන්න ඕනේ.

## Due date, පොලිය සහ පරක්කු ගාස්තුව

- කස්ටමර් දාද්දී WorkHub24 එකේ තියෙන **Monthly Rental** එක හරියටම දාන්න (සත ගාණත් එක්ක), **Tenor** එක ලෝන් කාලයට දාන්න.
- **පළමු due date** එක දැම්මම වාරික ඔක්කොමගේ දින ඉබේම හැදෙනවා.
- **Amount Finance** එක දැම්මොත් පොලිය පේනවා (ස්ටාෆ්ට විතරයි).
- Fintrex ෆෝන් එක due date එකෙන් දවස් 5කට පස්සේ lock වෙනවා. Lock වුණොත් විතරක් රු. 240ක් ඉබේම යෝජනා වෙනවා, වෙනස් කරන්න පුළුවන්. LesiPay එකට lock ගාස්තුවක් නැහැ.

## WorkHub24 ෆයිල් දාන හැටි

- Customers පිටුවේ ලිස්ට් එකෙන් "Waiting for details" තෝරලා "Import WorkHub24 files (CSV)" ඔබන්න (ඇඩ්මින්ට විතරයි). ෆයිල් කීපයක් එකපාර දාන්න පුළුවන්. ආයෙත් දැම්මට දෙපාරක් වැටෙන්නේ නැහැ, status එක විතරක් අලුත් වෙනවා.
- කස්ටමර් ආවම නම හෝ NIC එකෙන් හොයලා, මාස ගණන, පළමු due date සහ Total Outstanding දාලා Save කරන්න. QR එක එවෙලේම හැදෙනවා.
- Fintrex ගිණුම් අංකය පස්සේ දාන්න පුළුවන්. "No account number" ලිස්ට් එකෙන් ඒ අය පේනවා.

## දැනටමත් ගෙවන ලෝන් එකක් දාන හැටි

- "Already running" තෝරලා, ගෙවපු වාරික ගණන, දැන් ඉතුරු ගාණ, penalty සහ settlement ගාණ දාන්න.
- Penalty හෝ settlement ගාණ පස්සේ වෙනස් වුණොත් කස්ටමර්ගේ පිටුවේ "Penalty and settlement amounts" එකෙන් දාන්න.
- "Send update on WhatsApp" එකෙන් කස්ටමර්ට දැන් ගෙවන්න ඕන ගාණ, ඉතුරු ගාණ සහ ලින්ක් එක යනවා.
- Fintrex: WorkHub24 එකේ **Total Outstanding** ගාණ (- ලකුණත් එක්ක) දැම්මම ඉතුරු ගාණ හරියටම හැදෙනවා. පස්සේ වෙනසක් ආවොත් "Match with finance company" එකෙන් ආයෙත් සමාන කරන්න.
- LesiPay: ලෝන් ගාණ සහ මාස ගණන දැම්මම වාරිකය ගණන් හැදෙනවා (5% fee, වසරකට 38%). රිසිට් එකේ ගාණත් එක්ක බලන්න.

## ශාඛා සහ install කිරීම

- **ශාඛා:** ඇඩ්මින්ට ඕනම ශාඛා ලිස්ට් එකක යටම තියෙන "+ Add branch" එකෙන් අලුත් ශාඛා දාන්න පුළුවන්.
- **Android:** ලින්ක් එක Chrome එකෙන් ඕපන් කරලා "Install app" ඔබන්න.
- **PC:** Chrome හෝ Edge එකෙන් ඕපන් කරලා "Install app" ඔබන්න.
- **iPhone:** Safari එකෙන් ඕපන් කරලා Share > "Add to Home Screen".

## දැනගන්න

- ස්ටාෆ් කෙනා ලොග් වෙලා ඉන්න **බ්‍රව්සර් එකෙන්ම** QR ලින්ක් එක ඕපන් වෙන්න ඕනේ. ෆෝන් කැමරාව වෙන බ්‍රව්සර් එකක් ඕපන් කරනවා නම් ඇප් එකේ "Scan QR" පාවිච්චි කරන්න.
- වැරදි ගෙවීමක් මකන්න බැහැ. ඇඩ්මින්ට හේතුවක් දාලා "Cancel payment" කරන්න පුළුවන්; සටහන ඉතුරු වෙනවා.
- ස්ටිකර් එකක් නැති වුණොත් ඇඩ්මින්ට "Replace QR" ඔබන්න පුළුවන්. පරණ එක එවෙලේම නවතිනවා.
- `index.html` අලුත් කළොත් `config.js` සහ database එක වෙනස් වෙන්නේ නැහැ.

## Bank receipts

- `lib/` holds the receipt reader (Mozilla pdf.js 4.10.38 and Tesseract.js 7, both Apache-2.0). It runs on the phone or PC itself and loads only when a receipt is read.
- Receipt pictures and loan screenshots are not stored. They are read on the device and dropped. (The old private bucket `receipts` stays empty.)
- Android: install the app, then use Share in the bank app and pick Methmi Pay.

## Bill printer on the shop PC

Open `#/printer` on the PC with the thermal printer (Payments, Bill printer), choose the branch and press Start. Payments saved on phones for that branch print there.
`Bill Printer.bat` (in the shop's own folder, not in this repository) opens that page in its own Chrome window that prints without asking, to the Windows default printer.

## NIC in English

The NIC page reads the front and back of an identity card and writes the name and address in English letters, to copy into another system. Nothing is stored.

- "Read the card" works on the device itself with the Sinhala and Tamil files of Tesseract in `lib/` (Apache-2.0). It reads printed cards, not handwriting.
- "Read handwriting" sends the two photos to Claude through the Edge Function `supabase/functions/nic-read`. Deploy it with JWT checking off (it checks the staff login itself) and add the secret `ANTHROPIC_API_KEY` in Supabase, Edge Functions, Secrets. Until then the app says that this part is not set up.
