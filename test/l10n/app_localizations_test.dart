import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/trainer/data/trainer_plan_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets('English catalog and LTR direction are loaded', (tester) async {
    await tester.pumpWidget(const _LocalizedHarness(locale: Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Move up'), findsOneWidget);
    expect(find.text('Daily totals unavailable'), findsOneWidget);
    expect(find.text('Monday totals'), findsOneWidget);
    expect(find.text('Change profile photo'), findsOneWidget);
    expect(find.text('Profile photo updated.'), findsOneWidget);
    expect(find.text('Rename group'), findsOneWidget);
    expect(find.text('Leave group'), findsOneWidget);
    expect(find.text('Remove conversation from my list'), findsOneWidget);
    expect(find.text('Remove conversation?'), findsOneWidget);
    expect(find.text('Edit profile information'), findsOneWidget);
    expect(find.text('Date of birth'), findsOneWidget);
    expect(find.text('1 workout plan · 2 nutrition plans'), findsOneWidget);
    expect(find.text('0 workout plans · 2 nutrition plans'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('Settings'))),
        TextDirection.ltr);
    expect(
        Directionality.of(
            tester.element(find.text('1 workout plan · 2 nutrition plans'))),
        TextDirection.ltr);
  });

  testWidgets('Arabic catalog and RTL direction are loaded', (tester) async {
    await tester.pumpWidget(const _LocalizedHarness(locale: Locale('ar')));
    await tester.pumpAndSettle();
    expect(find.text('الإعدادات'), findsOneWidget);
    expect(find.text('تحريك لأعلى'), findsOneWidget);
    expect(find.text('الإجماليات اليومية غير متاحة'), findsOneWidget);
    expect(find.text('إجمالي الاثنين'), findsOneWidget);
    expect(find.text('تغيير الصورة الشخصية'), findsOneWidget);
    expect(find.text('تم تحديث الصورة الشخصية.'), findsOneWidget);
    expect(find.text('إعادة تسمية المجموعة'), findsOneWidget);
    expect(find.text('مغادرة المجموعة'), findsOneWidget);
    expect(find.text('إزالة المحادثة من قائمتي'), findsOneWidget);
    expect(find.text('هل تريد إزالة المحادثة؟'), findsOneWidget);
    expect(find.text('تعديل معلومات الملف الشخصي'), findsOneWidget);
    expect(find.text('تاريخ الميلاد'), findsOneWidget);
    expect(find.text('1 خطة تمارين · 2 خطتا تغذية'), findsOneWidget);
    expect(find.text('لا توجد خطط تمارين · 2 خطتا تغذية'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('الإعدادات'))),
        TextDirection.rtl);
    expect(
        Directionality.of(
            tester.element(find.text('1 خطة تمارين · 2 خطتا تغذية'))),
        TextDirection.rtl);
  });

  test('Arabic and English exerciseCount pluralization follows CLDR rules',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final ar = await AppLocalizations.delegate.load(const Locale('ar'));
    final en = await AppLocalizations.delegate.load(const Locale('en'));

    expect(ar.exerciseCount(0), 'لا توجد تمارين');
    expect(ar.exerciseCount(1), 'تمرين واحد');
    expect(ar.exerciseCount(2), 'تمرينان');
    expect(ar.exerciseCount(3), '3 تمارين');
    expect(ar.exerciseCount(10), '10 تمارين');
    expect(ar.exerciseCount(11), '11 تمرينًا');
    expect(ar.exerciseCount(100), '100 تمرين');

    expect(en.exerciseCount(0), '0 exercises');
    expect(en.exerciseCount(1), '1 exercise');
    expect(en.exerciseCount(2), '2 exercises');
  });

  test('AppLocalizations.error maps specific failures and reserves network text for offline errors',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final ar = await AppLocalizations.delegate.load(const Locale('ar'));

    expect(
      ar.error(
        const TrainerPlanFailure(
          'This trainee is not actively assigned to you.',
        ),
      ),
      'هذا المتدرب غير معيّن لك حاليًا.',
    );

    expect(
      ar.error(const PostgrestException(message: 'rls', code: '42501')),
      'ليس لديك صلاحية لتنفيذ هذا الإجراء.',
    );

    expect(
      ar.error(const PostgrestException(message: 'missing', code: 'PGRST204')),
      'قاعدة البيانات على الخادم لا تدعم هذا الإجراء بعد.',
    );

    expect(
      ar.error(const SocketException('Failed host lookup')),
      'تعذر الاتصال بالإنترنت. تحقق من اتصالك وحاول مرة أخرى.',
    );

    // Unknown non-network error must NOT claim a connection issue.
    expect(
      ar.error(StateError('unexpected_bug')),
      'حدث خطأ أثناء تنفيذ الطلب. يرجى المحاولة مرة أخرى.',
    );
  });
}

class _LocalizedHarness extends StatelessWidget {
  const _LocalizedHarness({required this.locale});
  final Locale locale;

  @override
  Widget build(BuildContext context) => MaterialApp(
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(context.l10n.text('Settings')),
              Text(context.l10n.text('Move up')),
              Text(context.l10n.text('Daily totals unavailable')),
              Text(context.l10n.text('Change profile photo')),
              Text(context.l10n.text('Profile photo updated.')),
              Text(context.l10n.text('Rename group')),
              Text(context.l10n.text('Leave group')),
              Text(context.l10n.text('Remove conversation from my list')),
              Text(context.l10n.text('Remove conversation?')),
              Text(context.l10n.text('Edit profile information')),
              Text(context.l10n.text('Date of birth')),
              Text(context.l10n.text('{day} totals',
                  values: {'day': context.l10n.text('Monday')})),
              Text(context.l10n.traineePlanCounts(workouts: 1, nutrition: 2)),
              Text(context.l10n.traineePlanCounts(workouts: 0, nutrition: 2)),
            ]),
          ),
        ),
      );
}
