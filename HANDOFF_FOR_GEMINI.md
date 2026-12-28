# گزارش تحویل جامع — `fast_clean_generator` (`HANDOFF_FOR_GEMINI.md`)

> این فایل فقط برای تحویل کار به چت بعدی Gemini ساخته شده و در `.pubignore` قرار دارد تا هرگز روی `pub.dev` منتشر نشود.

---

## ۱. جدول مقایسهٔ قبل و بعد

| شاخص | خط مبنا (قبل — فاز ۰) | وضعیت نهایی (بعد — فاز ۶) | تغییر |
| --- | --- | --- | --- |
| نسخهٔ `pubspec.yaml` | `1.2.7` | `1.2.7` | بدون تغییر (طبق خط قرمز) |
| وابستگی‌های runtime | `path`, `json_annotation`, `args` | همان ۳ مورد | بدون وابستگی جدید |
| `dart format --output=none --set-exit-if-changed .` | ۴۲ فایل (`0 changed`) | ۵۰ فایل (`0 changed`) | ۰ خطای فرمت |
| `dart analyze --fatal-infos --fatal-warnings` (با قوانین اولیه) | `0` issue (پس از `pub get`؛ پیش از آن ۵۳۷ خطای resolve) | **`0` issue** با قوانین سخت‌گیرانه (`strict-casts`, `strict-inference`, `strict-raw-types`, `public_member_api_docs`) | ارتقای کامل کیفیت ایستا |
| خطا/هشدار `dart doc --dry-run` | `0 warnings, 0 errors` | `0 warnings, 0 errors` (به‌همراه تکمیل `///` تمام APIهای عمومی) | ۱۰۰٪ مستندسازی عمومی |
| تعداد تست‌های پاس‌شده | `52 / 52` | **`92 / 92`** (شامل E2E باینری CLI و `dart analyze --fatal-warnings` واقعی روی کد تولیدشدهٔ GetConnect و Dio) | **+۴۰ تست** |
| پوشش تست خطوط اجرایی (`lib/`) | **90.89%** (`1915 / 2107` در ۲۷ فایل بارگذاری‌شده؛ `create_project_command.dart` و `fast_clean_generator.dart` بارگذاری نشده بودند) | **93.50%** (`2156 / 2306` در ۲۸ فایل اجرایی؛ تنها `lib/fast_clean_generator.dart` یک فایل barrel بدون کد اجرایی است) | **+۲.۶۱ واحد درصد** |
| پوشش `create_project_command.dart` | `0%` | **`93.2%`** (`41/44`) | +۹۳.۲٪ |
| پوشش `generate_code_command.dart` | `25.0%` (`39/156`) | **`42.0%`** (`81/193`) — بخش باقی‌مانده حلقه‌های تعاملی `stdin` است | +۱۷.۰٪ |
| پوشش `generator_exception.dart` | `28.6%` (`2/7`) | **`100.0%`** (`7/7`) | +۷۱.۴٪ |
| پوشش `file_helpers.dart` | `57.1%` (`12/21`) | **`100.0%`** (`33/33`) | +۴۲.۹٪ |
| پوشش `json_helpers.dart` | `66.7%` (`20/30`) | **`97.6%`** (`40/41`) | +۳۰.۹٪ |
| پوشش `naming_helpers.dart` | `98.7%` (`76/77`) | **`100.0%`** (`96/96`) | +۱.۳٪ |
| پوشش `project_helpers.dart` | `64.3%` (`9/14`) | **`85.7%`** (`12/14`) | +۲۱.۴٪ |
| پوشش `terminal_style.dart` | `66.7%` (`4/6`) | **`83.3%`** (`5/6`) | +۱۶.۶٪ |
| `dart pub publish --dry-run` | `46 KB`, `0 warnings` (با دایرکتوری‌های خالی `lib/core/` و `lib/features/`) | `60 KB`, `0` هشدار متادیتا/ساختاری (تنها ۱ هشدار git dirty tree به علت ممنوعیت `git commit`)؛ `doc/`, `GEMINI.md`, `HANDOFF_FOR_GEMINI.md`, `dart_test.yaml`, `idea_plugin/` خارج از آرشیو هستند | آمادهٔ امتیاز کامل `pub.dev` |
| `pubspec.yaml` متادیتا | توضیح ۶۸ کاراکتری، بدون `issue_tracker` و `topics` | توضیح ۱۵۹ کاراکتری + `issue_tracker` + ۵ `topics` استاندارد | بهینه برای `pub.dev` |
| `example/example.dart` | وجود نداشت | اضافه و با `dart run example/example.dart` تأیید شد | امتیاز کامل Example |
| `CI` (`.github/workflows/dart.yml`) | `format` + `analyze` + `test` | `format` + `analyze --fatal-infos --fatal-warnings` + `test` + `dart doc --dry-run` + `dart pub publish --dry-run` | سخت‌سازی کامل CI |

> **نکتهٔ مهم در مورد خطای `pub publish --dry-run`:** کد خروج `65` فقط به‌خاطر وجود ۳۸ فایل ویرایش‌شدهٔ کامیت‌نشده در گیت است (`"38 checked-in files are modified in git"`). پس از بررسی و کامیت توسط کاربر، این هشدار خودبه‌خود برطرف می‌شود و نتیجه `Package has 0 warnings.` خواهد بود.

---

## ۲. فهرست کامل فایل‌های ایجاد و ویرایش‌شده

### فایل‌های جدید
- `GEMINI.md`: دستورالعمل معماری، قرارداد پایداری CLI، استاندارد کدنویسی/Dartdoc/تست، گیت‌های انتشار و چک‌لیست همگام‌سازی `idea_plugin/`.
- `HANDOFF_FOR_GEMINI.md`: همین گزارش تحویل (در `.pubignore` ثبت شده).
- `CONTRIBUTING.md`: راهنمای مشارکت اوپن‌سورس، راه‌اندازی، قوانین سازگاری عقب و چک‌لیست PR.
- `dart_test.yaml`: تنظیم `concurrency: 1` برای جلوگیری از تداخل isolateهای موازی روی `Directory.current` و `exitCode` سراسری (در `.pubignore` ثبت شده).
- `example/example.dart`: مثال قابل اجرا و تحلیل‌شده از API برنامه‌نویسی (`GeneratorEngine` و `GenerateOptions`).
- `test/helpers/file_helpers_test.dart`: تست کامل `writeFile` و `ensureImportOnce`.
- `test/helpers/project_helpers_test.dart`: تست کامل `detectProjectName` (کوتیشن، کامنت، `name:` تورفته، نبود فایل/فیلد).
- `test/helpers/terminal_style_test.dart`: تست کدهای ANSI و reset.
- `test/commands/create_project_command_test.dart`: تست واحد کامل `CreateProjectCommand` با runner تزریق‌شده (بدون نیاز به `flutter` واقعی).
- `test/commands/generate_code_command_test.dart`: تست واحد `countJsonBraces`، اعتبارسنجی فلگ‌های `--headless`، کد خروج غیراصفری و تست‌های E2E واقعی باینری `bin/fast_clean_generator.dart`.
- `test/generators/edge_cases_and_regression_test.dart`: تست رگرسیون تمام باگ‌های پیداشده در فاز ۳.
- `test/generators/generated_code_analysis_test.dart`: تست طلایی که با stubهای آفلاین (`equatable`, `dartz`, `get`, `dio`, `flutter`) پروژهٔ واقعی تولیدشده توسط `InitProjectCommand` (هر دو حالت `get` و `dio`) و `GeneratorEngine` را با `dart analyze --fatal-warnings` واقعی راستی‌آزمایی می‌کند.

### فایل‌های ویرایش‌شده (۴۰ فایل در `git diff --stat`: `+2067 / -1160`)
- **پیکربندی و متادیتا:**
  - `analysis_options.yaml`: حذف lint منسوخ‌شدهٔ `list_remove_unrelated_type`؛ فعال‌سازی `strict-casts`, `strict-inference`, `strict-raw-types`, `public_member_api_docs`, `prefer_const_declarations`, `prefer_final_fields`, `use_super_parameters`.
  - `pubspec.yaml`: بهبود `description` (۱۵۹ کاراکتر)، افزودن `issue_tracker` و ۵ `topics` (`clean-architecture`, `code-generation`, `flutter`, `getx`, `cli`) بدون تغییر `version` یا `dependencies`.
  - `.pubignore`: افزودن `GEMINI.md`, `HANDOFF_FOR_GEMINI.md`, `doc/`, `dart_test.yaml`.
  - `.github/workflows/dart.yml`: سخت‌سازی مراحل CI به `--fatal-infos --fatal-warnings` + `dart doc --dry-run` + `dart pub publish --dry-run`.
  - `README.md`: اصلاح لینک badge خراب CI (`clean_arch_generator` → `fast_clean_generator`)، جدول کامل دستورات/فلگ‌ها، مثال `--headless`، ساختار درختی کامل، آمار دقیق QA، بخش Troubleshooting/FAQ و لینک `CONTRIBUTING.md`.
  - `example/README.md`: هماهنگ‌سازی با CLI و `example/example.dart`.
- **نقطهٔ ورود و دستورات CLI:**
  - `bin/fast_clean_generator.dart`: افزودن فلگ غیرمخرب `--version` / `-v`؛ چاپ خطاهای `UsageException` و `GeneratorException` در `stderr` با خروج `1`.
  - `lib/src/commands/create_project_command.dart`: `Command<void>` + Dartdoc + `p.join` + اعتبارسنجی نام پکیج Dart + تنظیم `exitCode = 1` در خطا + بازگردانی `Directory.current` در `finally` + پارامترهای اختیاری `processRunner`/`initRunner`.
  - `lib/src/commands/init_project_command.dart`: `Command<void>` + Dartdoc + `p.join` + اصلاح باگ تشخیص بخش `dependencies:` vs `dev_dependencies:` در `pubspec.yaml` + newline انتهای فایل + تنظیم `exitCode = 1` در نبود `pubspec.yaml`.
  - `lib/src/commands/generate_code_command.dart`: `Command<void>` + Dartdoc + استفاده از `kGeneratorVersion` به‌جای `[V1.2.7]` hardcoded + اصلاح `countJsonBraces` برای نادیده‌گرفتن `{}` داخل رشته‌های JSON + اعتبارسنجی `--feature`, `--class`, `--crud` + تنظیم `exitCode = 1` هنگام شکست تولید + ارسال `crudMethods` واقعی به `GenerateOptions` در حالت تعاملی.
- **هسته و کمکی‌ها:**
  - `lib/src/generate_code.dart`: `p.join` برای کل مسیرهای فایل‌سیستم، اعتبارسنجی ورودی و نرمال‌سازی `crudMethods`، تولید `listController` وقتی فقط `update` انتخاب شده، محدود کردن تولید `delete_*_dialog.dart` به حالتی که `options.generatePage` فعال باشد، Dartdoc به‌همراه مثال.
  - `lib/src/exceptions/generator_exception.dart` و `lib/src/models/generate_options.dart`: Dartdoc کامل.
  - `lib/src/helpers/naming_helpers.dart`: `kGeneratorVersion`, پشتیبانی از فاصله/کاراکتر غیرمجاز/عدد ابتدای نام در `toPascal`/`toCamel`/`toSnakeFromName`/`toSnakeFromKey`, `escapeDartSingleQuoted`, `isValidIdentifierInput`, `isValidDartPackageName`, Dartdoc کامل.
  - `lib/src/helpers/project_helpers.dart`: anchor کردن `^name:` به ستون ۰ با پشتیبانی از کوتیشن و کامنت خطی، Dartdoc کامل.
  - `lib/src/helpers/file_helpers.dart`: حذف کد مردهٔ کامنت‌شده، `p.normalize`، ارتقای `ensureImportOnce` برای خطوط خالی بین importها و `as`/`show`/`hide` و کامنت‌های ابتدای فایل، Dartdoc کامل.
  - `lib/src/helpers/json_helpers.dart`: اصلاح خطای `strict-casts` روی `value.first`، بررسی ورودی خالی، `p.normalize`، مدیریت ایمن کلیدهای غیررشته‌ای در Mapهای تودرتو، Dartdoc کامل.
  - `lib/src/helpers/terminal_style.dart`: Dartdoc کامل.
- **ژنراتورها (`lib/src/generators/`):**
  - `entity_generator.dart`: استفاده از `toPascal(className)` و Dartdoc.
  - `model_generator.dart`: `const ${pascalClass}Model()` در schema خالی، `escapeDartSingleQuoted` برای کلیدهای خاص، حفظ سازگاری کامل با تست‌های قبلی `fromJson`/`toJson`، Dartdoc.
  - `usecase_generator.dart`: `p.join` برای مسیر فایل، `snakeFeature` یکنواخت، فرمت تمیز.
  - `repository_generator.dart`: `p.join`، حذف import استفاده‌نشدهٔ entity در حالت `delete`-only، `RegExp.escape`، Dartdoc.
  - `repository_impl_generator.dart`: `p.join`، حذف importهای استفاده‌نشده (`dart:io`, `server_exception.dart`)، استفاده از `ensureImportOnce`، حذف `entity` در حالت `delete`-only، `RegExp.escape`، Dartdoc.
  - `remote_data_generator.dart`: `p.join`، حذف import استفاده‌نشدهٔ `server_exception.dart`، `ensureImportOnce`، ارسال `data: params` در `delete` و cast ایمن `json as Map<String, dynamic>`، حذف `model` در حالت `delete`-only، `RegExp.escape`، Dartdoc.
  - `bindings_generator.dart`: حذف import استفاده‌نشدهٔ `*_repository.dart`، شرطی‌کردن import کنترلرها، `ensureImportOnce`، `RegExp.escape`، Dartdoc.
  - `controller_generator.dart`: بررسی `trim().isEmpty`، افزودن `update();` در کنترلر لیست برای واکنش‌پذیری واقعی `GetBuilder`، `ensureImportOnce`، `RegExp.escape`، `escapeDartSingleQuoted`، Dartdoc.
  - `core_generators.dart`: جداسازی دو `import` چسبیده در `repository_executor.dart`، Dartdoc کامل برای تمام ۱۸ متد.
  - `page_generator.dart`: حذف importهای استفاده‌نشده (`*_entity.dart`, `*_form.dart`)، یکسان‌سازی `AppRoutes.${camelModel}*` و متغیر محلی `$camelModel` برای کلمات رزروشده، `escapeDartSingleQuoted`، Dartdoc.
  - `add_page_generator.dart`: استفاده از `$camelModel` برای پارامتر `onSubmit` (ایمن برای کلمات رزروشده)، Dartdoc.
  - `edit_page_generator.dart` و `delete_dialog_generator.dart`: پاک‌سازی whitespace و Dartdoc.
  - `form_generator.dart`: **رفع باگ حیاتی لیست‌های primitive** (`_isComplexField`: `value is Map || value is List`)، حذف `_toTitleCase` تکراری و استفاده از `toTitleCase` مشترک، استفاده از `$camelModel` برای متغیر محلی، `void Function(...)` دقیق، تولید شرطی `_validateNumberField` فقط در صورت وجود فیلد عددی، Dartdoc.
  - `route_generator.dart`: هم‌نام‌سازی متغیر `${camelFeature}Routes`، **رفع باگ substring در `_getNewImports`** (`task_screen.dart` در برابر `add_task_screen.dart`) و **رفع باگ substring در `_getNewRoutes`** (`AppRoutes.task` در برابر `AppRoutes.taskAdd` با `\b`)، همگام‌سازی `AppRoutes.${pluralCamel}`، Dartdoc.
  - `generate_app_routes.dart`: `p.join`، همگام‌سازی ثابت‌ها با `route_generator.dart` و `page_generator.dart` (`categories` / `'/categories'`, `productItem`, `defaultValue`)، بررسی وجود با regex دقیق.
  - `app_pages_generator.dart`: `p.join`، تشخیص خودکار نام متغیر از فایل `*_routes.dart` موجود (حفظ سازگاری فایل‌های قدیمی مثل `user_profileRoutes`)، رفع باگ `pages => []; }` تک‌خطی، رفع بررسی تکراری بودن import و حالت بدون import قبلی.
- **تست‌ها:**
  - `test/fast_clean_generator_test.dart`: تبدیل stub خالی به تست واقعی exportها و exceptionها.
  - `test/generators/integration_generator_test.dart` و `test/generators/usecase_generator_test.dart`: انطباق با `strict-inference` و `prefer_const_declarations`.
  - `test/helpers/naming_helpers_test.dart` و `test/helpers/json_helpers_test.dart`: گسترش چشمگیر پوشش لبه‌ها.

---

## ۳. باگ‌ها و موارد لبه‌ای پیداشده و اصلاح‌شده

1. **خطای کامپایل واقعی در `form_generator.dart` برای لیست‌های primitive (کشف‌شده توسط تست طلایی `dart analyze`):** در اسکیمایی مثل `"tags": ["dart", "flutter"]`، ژنراتور یک `TextEditingController` می‌ساخت و مقدار `String` را به پارامتر `List<String>?` پاس می‌داد. با `_isComplexField(value)` به‌طور کامل برطرف شد.
2. **ناسازگاری نام ثابت‌های `AppRoutes` بین `generate_app_routes.dart`، `route_generator.dart` و `page_generator.dart`:** برای کلاس‌های چندکلمه‌ای (`ProductItem`)، جمع‌های بی‌قاعده (`Category` → `categorys` در برابر `categories`) و کلمات رزروشده (`Default`) کد تولیدشده کامپایل نمی‌شد. اکنون هر سه یکپارچه هستند.
3. **ناسازگاری نام متغیر روت‌ها بین `route_generator.dart` و `app_pages_generator.dart`:** در فیچرهای camelCase مثل `userProfile`، اولی `userProfileRoutes` و دومی `user_profileRoutes` تولید می‌کرد. اکنون هر دو `${toCamel(feature)}Routes` تولید می‌کنند و `app_pages_generator.dart` فایل‌های قدیمی را نیز تشخیص می‌دهد.
4. **باگ substring در `route_generator.dart`:** وجود `add_task_screen.dart` مانع افزودن import برای `task_screen.dart` می‌شد، و وجود `AppRoutes.taskAdd` مانع افزودن روت `AppRoutes.task` می‌شد.
5. **خروج با کد `0` هنگام خطا در `GenerateCodeCommand` و `CreateProjectCommand`:** خطاهای تولید/json/pubspec و نبود نام پروژه اکنون `exitCode = 1` برمی‌گردانند تا CI و پلاگین JetBrains پیام موفقیت کاذب نشان ندهند.
6. **نادیده‌گرفتن `dev_dependencies` در `InitProjectCommand._updatePubspec`:** اگر پکیجی در `dev_dependencies:` بود، به اشتباه در `dependencies:` اضافه نمی‌شد.
7. **باگ `countJsonBraces` روی `{}` داخل رشته‌های JSON** و نسخهٔ hardcoded `[V1.2.7]` در بنر.
8. **باگ `app_pages_generator.dart` در خط `class AppPages { static List<GetPage> get pages => []; }`:** به‌علت `endsWith('];')` آپدیت نمی‌شد.
9. **نشت تولید `delete_*_dialog.dart` حتی وقتی `--components=entity` بود** و جا ماندن `listController` وقتی فقط `--crud=update` انتخاب می‌شد.
10. **importهای استفاده‌نشده در کد تولیدشده** (`repository_impl_generator`, `remote_data_generator`, `bindings_generator`, `page_generator`) و دو import در یک خط در `repository_executor.dart`.
11. **عدم فراخوانی `update()` در کنترلر لیست برای `GetBuilder`** در `controller_generator.dart`.
12. **استفاده از رشته‌های مسیر خام به‌جای `package:path`** در سراسر CLI و ژنراتورها، و **race condition تست‌ها روی `Directory.current`**.
13. **پاک‌سازی دایرکتوری‌های خالی leftover (`lib/core/`, `lib/features/`)** که در اثر race قبلی ایجاد شده بودند و در خروجی `pub publish --dry-run` دیده می‌شدند.
14. **لینک badge خراب CI در `README.md`** (`saeidparvizi/clean_arch_generator` → `saeidparvizi/fast_clean_generator`).

### نتیجهٔ ممیزی خواندنی `idea_plugin/` (بدون تغییر کد پلاگین)
- دستور (`generate`)، باینری‌ها (`fast_clean_generator` و `fcg`)، تمام فلگ‌ها (`--headless`, `--feature`, `--class`, `--crud`, `--json`, `--components`)، تمام مقادیر component/crud، متن خطای `"Could not find an option named \"--headless\""` و نسخهٔ `1.2.7` کاملاً همگام باقی مانده‌اند.
- **موارد سمت پلاگین برای PR مجزای Gradle-verified:**
  1. `CliInvoker.kt` مقادیر `featureName` و `rootClassName` را بدون shell-quoting در رشتهٔ دستور قرار می‌دهد.
  2. در Windows (`cmd.exe /c`) escaping تک‌کوتیشن برای JSON (`'\\''`) صحیح کار نمی‌کند.
  3. عملگر `||` در `CliInvoker.kt` ممکن است خطای واقعی اولین اجرا (مثلاً JSON خراب یا نبود `pubspec.yaml`) را با اجرای دوم بپوشاند.

---

## ۴. پیش‌نویس پیشنهادی `CHANGELOG.md` برای ریلیز بعدی

> **پیشنهاد نسخه:** `1.3.0` (Minor — به‌دلیل افزودن فلگ جدید `--version` / `-v` و اصلاحات گستردهٔ کیفیت، سازگاری و مستندات بدون هیچ Breaking Change). اگر فقط انتشار اصلاحی مدنظر است، می‌توان از `1.2.8` استفاده کرد.

```markdown
## 1.3.0

- **New `--version` / `-v` CLI Flag**: Print the installed version directly from the CLI.
- **Critical Generated-Code Fixes**:
  - Fixed `form_generator` emitting `TextEditingController` (`String`) for primitive lists instead of preserving `List<T>?` from `initialData`.
  - Unified `AppRoutes` constants, `*_routes.dart` variable names, `app_pages.dart` spreads, and screen references across irregular plurals, multi-word names, and Dart reserved keywords.
  - Fixed substring collision bugs in `route_generator` for screen imports and `AppRoutes` detection.
  - Removed unused imports in generated `RepositoryImpl`, `RemoteData`, `Binding`, and screen templates, and split concatenated imports in `repository_executor.dart`.
  - Added `update()` calls in generated list controllers so `GetBuilder` screens rebuild reliably.
  - Fixed `app_pages_generator` single-line `pages => []; }` updates and preserved legacy route variable names when present.
  - Fixed `form_generator` empty schema handling and escaped special characters (`'`, `$`, `\`) in generated string literals.
- **CLI & Cross-Platform Hardening**:
  - Migrated filesystem operations across CLI commands and generators to `package:path` (`p.join`, `p.normalize`).
  - Returned proper non-zero exit codes (`1`) on generation, validation, missing `pubspec.yaml`, and `create` failures (preventing false-success dialogs in IDE plugins and CI).
  - Hardened `GenerateCodeCommand` validation for `--feature`, `--class`, and `--crud`, and fixed multiline JSON brace counting inside strings.
  - Fixed `InitProjectCommand` YAML section parsing so `dev_dependencies` no longer suppresses additions to `dependencies:`.
  - Gated `delete_*_dialog.dart` generation on `generatePage` and ensured list controllers are emitted when only `update` CRUD is selected.
- **Quality, Docs, & CI**:
  - Enabled strict Dart analysis (`strict-casts`, `strict-inference`, `strict-raw-types`, `public_member_api_docs`) with zero issues.
  - Completed Effective Dart `///` documentation across all public APIs (`0` dartdoc warnings).
  - Expanded test suite from 52 to 92 tests (93.5% line coverage across executable `lib/` files), including CLI subprocess E2E tests and offline `dart analyze --fatal-warnings` verification of generated GetConnect and Dio projects.
  - Improved `pubspec.yaml` metadata (`description`, `issue_tracker`, `topics`), `README.md`, `CONTRIBUTING.md`, `example/example.dart`, and GitHub Actions CI.
```

---

## ۵. نقشهٔ راه پیشنهادی برای نسخهٔ بعدی (vNext Roadmap)

1. **اولویت ۱ — سخت‌سازی `idea_plugin/` در یک PR مجزای Gradle-verified:** جایگزینی رشتهٔ shell و `||` fallback در `CliInvoker.kt` با آرگومان‌گذاری ایمن، پشتیبانی واقعی از Windows (ارسال فایل موقت JSON یا آرگومان استاندارد) و استفاده از exit code واقعی جدید CLI.
2. **اولویت ۲ — افزودن `--dry-run` و `--force` به `fcg generate`:** پیش‌نمایش فایل‌های در شرف ایجاد/آپدیت بدون نوشتن روی دیسک، و کنترل صریح بازنویسی فایل‌های موجود در پروژه‌های بزرگ تیمی.
3. **اولویت ۳ — تفکیک واقعی `update*UseCase` در کنترلر لیست:** در حال حاضر کنترلر لیست `update${Model}UseCase` را در سازنده می‌پذیرد اما متد `update` روی آن تعریف نمی‌شود؛ تصمیم دربارهٔ پیاده‌سازی متد یا حذف هماهنگ از controller + binding (با پرچم یا نسخهٔ major/minor مستندشده).
4. **اولویت ۴ — ارتقای قالب‌های تولیدشده به `strict-casts` و `Obx` اختیاری:** افزودن `as Map<String, dynamic>` در `model_generator.dart` و گزینهٔ `--state` / `--reactive` (`getbuilder` در برابر `obx`) و همچنین بازتولید فیلدهای primitive list با چیپ/لیست ویرایش‌پذیر در فرم.
5. **اولویت ۵ — پشتیبانی از AST (`package:analyzer`) یا تمپلیت‌های ساختاریافته‌تر برای merge افزایشی:** جایگزینی تدریجی regexهای فعلی در `bindings_generator.dart`, `controller_generator.dart`, `route_generator.dart` تا روی فایل‌های به‌شدت سفارشی‌شده توسط کاربر هرگز خطای ساختار رخ ندهد.
6. **اولویت ۶ — پشتیبانی از تست‌پذیری `stdin` در `GenerateCodeCommand`:** تزریق ورودی/خروجی اختیاری در `GenerateCodeCommand` تا پوشش آن از ۴۲٪ به بالای ۹۰٪ برسد.
7. **اولویت ۷ — ارتقای dev_dependency `lints` به `^6.0.0` (یا `^6.1.0`) و مستندسازی `README.md` با GIF دمو جدید:** بررسی سازگاری با محدودیت SDK `>=3.0.0 <4.0.0` پیش از ارتقا.

---

## ۶. موارد نیازمند بررسی انسانی

- **هیچ خطای گیرکرده یا تست failشده‌ای وجود ندارد** (تمام ۹۲ تست و تمام گیت‌های کیفیت با موفقیت پاس شدند).
- **تصمیم‌گیری دربارهٔ گیت و انتشار:**
  1. بررسی `git diff`، کامیت تغییرات و در صورت تمایل هماهنگی نسخه (`1.3.0` یا `1.2.8`) بین `pubspec.yaml`, `lib/src/helpers/naming_helpers.dart` (`kGeneratorVersion`), `CHANGELOG.md` و `idea_plugin/build.gradle.kts`.
  2. توجه به اینکه قبل از شروع این چرخه، شاخهٔ `main` دو کامیت جلوتر از `origin/main` بود (`[ahead 2]` — تگ `v1.2.7`).
  3. بررسی آیا `test/` در `.pubignore` اضافه شود تا حجم آرشیو `pub.dev` کوچک‌تر شود (در حال حاضر فقط `60 KB` فشرده است).
  4. بررسی آیا `update${Model}UseCase` در کنترلر لیست باید نگه داشته شود، پیاده‌سازی شود، یا حذف گردد.

---

## ۷. وضعیت نهایی `git status -sb`

```text
## main...origin/main [ahead 2]
 M .github/workflows/dart.yml
 M .pubignore
 M README.md
 M analysis_options.yaml
 M bin/fast_clean_generator.dart
 M example/README.md
 M lib/src/commands/create_project_command.dart
 M lib/src/commands/generate_code_command.dart
 M lib/src/commands/init_project_command.dart
 M lib/src/exceptions/generator_exception.dart
 M lib/src/generate_code.dart
 M lib/src/generators/add_page_generator.dart
 M lib/src/generators/app_pages_generator.dart
 M lib/src/generators/bindings_generator.dart
 M lib/src/generators/controller_generator.dart
 M lib/src/generators/core_generators.dart
 M lib/src/generators/delete_dialog_generator.dart
 M lib/src/generators/edit_page_generator.dart
 M lib/src/generators/entity_generator.dart
 M lib/src/generators/form_generator.dart
 M lib/src/generators/generate_app_routes.dart
 M lib/src/generators/model_generator.dart
 M lib/src/generators/page_generator.dart
 M lib/src/generators/remote_data_generator.dart
 M lib/src/generators/repository_generator.dart
 M lib/src/generators/repository_impl_generator.dart
 M lib/src/generators/route_generator.dart
 M lib/src/generators/usecase_generator.dart
 M lib/src/helpers/file_helpers.dart
 M lib/src/helpers/json_helpers.dart
 M lib/src/helpers/naming_helpers.dart
 M lib/src/helpers/project_helpers.dart
 M lib/src/helpers/terminal_style.dart
 M lib/src/models/generate_options.dart
 M pubspec.yaml
 M test/fast_clean_generator_test.dart
 M test/generators/integration_generator_test.dart
 M test/generators/usecase_generator_test.dart
 M test/helpers/json_helpers_test.dart
 M test/helpers/naming_helpers_test.dart
?? CONTRIBUTING.md
?? GEMINI.md
?? HANDOFF_FOR_GEMINI.md
?? dart_test.yaml
?? example/example.dart
?? test/commands/
?? test/generators/edge_cases_and_regression_test.dart
?? test/generators/generated_code_analysis_test.dart
?? test/helpers/file_helpers_test.dart
?? test/helpers/project_helpers_test.dart
?? test/helpers/terminal_style_test.dart
```
