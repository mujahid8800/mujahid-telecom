# Mujahid Telecom Android

এই repository-তে Capacitor ভিত্তিক Android build workflow যোগ করা হয়েছে।

## APK তৈরি
1. GitHub repository-তে **Actions** খুলুন।
2. **Build Mujahid Telecom Android APK** workflow নির্বাচন করুন।
3. **Run workflow** চাপুন।
4. সফল হলে workflow-এর Artifacts থেকে `mujahid-telecom-debug-apk` ডাউনলোড করুন।

এটি পরীক্ষামূলক debug APK। Google Play Store-এ প্রকাশের জন্য পরবর্তীতে signed Android App Bundle (AAB), release signing এবং Play Console setup প্রয়োজন।

## Admin
অ্যাপের হোমপেজে Private Storage Manager-এর লিংক রয়েছে। Supabase login এবং profiles.role=admin যাচাই ছাড়া Storage Manager খুলবে না। পূর্ণ wallet/payment/offer admin dashboard এখনও নির্মাণাধীন।
