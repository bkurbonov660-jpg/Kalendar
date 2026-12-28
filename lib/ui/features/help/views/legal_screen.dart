import 'package:material_ui/material_ui.dart';

import '../../../core/app_theme.dart';

enum LegalDocType { privacy, terms }

/// Crisp, factual Russian Privacy Policy and User Agreement tailored to Ritm's
/// local-only architecture (zero cloud servers, zero tracking SDKs).
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.type});

  final LegalDocType type;

  @override
  Widget build(BuildContext context) {
    final isPrivacy = type == LegalDocType.privacy;
    final title = isPrivacy
        ? 'Политика конфиденциальности'
        : 'Пользовательское соглашение';
    final sections = isPrivacy ? _privacySections : _termsSections;
    final c = context.ritm;

    return Scaffold(
      appBar: AppBar(title: Text(title, overflow: TextOverflow.ellipsis)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          6,
          16,
          MediaQuery.viewPaddingOf(context).bottom + 24,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Приложение Ritm (com.ritm.app)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  'Редакция от 27 декабря 2026 г.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final section in sections) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.heading,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    section.body,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: c.textPrimary.withValues(alpha: 0.88),
                      height: 1.48,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}

class _LegalSection {
  const _LegalSection(this.heading, this.body);
  final String heading;
  final String body;
}

const _privacySections = [
  _LegalSection(
    '1. Общие положения',
    'Настоящая Политика конфиденциальности описывает порядок обработки данных в мобильном приложении Ritm (далее — «Приложение»). '
        'Приложение разработано по принципу локального хранения: мы не требуем регистрации и не собираем персональные данные на собственных серверах.',
  ),
  _LegalSection(
    '2. Какие данные хранятся и как они защищены',
    'Все пользовательские данные (график рабочих смен, ставки, премии, переработки, штрафы, заметки, настроение, '
        'финансовые цели, регулярные и разовые расходы, шаблоны смен и настройки) хранятся исключительно на вашем устройстве '
        'и шифруются по стандарту AES-256-GCM (ключи записей скрыты через HMAC-SHA256). Ключ шифрования хранится в системном '
        'защищённом хранилище ОС (Android Keystore / iOS Keychain). Кэш публичных и ручных курсов валют (exchange_rates) '
        'хранится локально без шифрования содержимого. Разработчик не имеет доступа к этим сведениям.',
  ),
  _LegalSection(
    '3. Сетевые запросы',
    'Доступ к интернету используется исключительно по защищённому протоколу HTTPS для получения открытых ежедневных курсов валют '
        '(RUB, TJS, UZS, KZT, USD, EUR, KRW, CNY) из публичных источников: ЦБ РФ (cbr-xml-daily.ru) и резервного сервиса open.er-api.com. '
        'Никакие ваши суммы, расписания, заметки или идентификаторы устройства при этом не передаются.',
  ),
  _LegalSection(
    '4. Аналитика, реклама и третьи лица',
    'Приложение не содержит рекламных SDK, систем поведенческой аналитики, скрытых трекеров или механизмов передачи/продажи данных третьим лицам.',
  ),
  _LegalSection(
    '5. Локальные уведомления',
    'Ежедневные напоминания о проверке графика полностью добровольны и планируются локально операционной системой устройства. '
        'Разрешение на уведомления запрашивается при включении переключателя в разделе «Ещё», '
        'а также повторно при импорте резервной копии, в которой напоминания включены.',
  ),
  _LegalSection(
    '6. Резервные копии и удаление',
    'Экспорт резервной копии выполняется только по вашему нажатию в виде зашифрованного файла (.ritm.json), защищённого вашим паролем (PBKDF2-HMAC-SHA256 + AES-256-GCM). '
        'Автоматическое облачное резервирование и перенос данных между устройствами Android отключены. Вы можете полностью удалить все локальные записи в разделе «Ещё → Удалить все данные». '
        'При удалении Приложения с устройства зашифрованная база также удаляется операционной системой.',
  ),
  _LegalSection(
    '7. Изменения политики',
    'При добавлении новых функций (например, опциональной синхронизации в будущих версиях) настоящая Политика будет обновлена до ввода таких функций.',
  ),
  _LegalSection(
    '8. Контакты',
    'Связаться с разработчиком можно через страницу приложения в магазине (RuStore) или репозиторий проекта.',
  ),
];

const _termsSections = [
  _LegalSection(
    '1. Принятие условий',
    'Устанавливая и используя мобильное приложение Ritm, вы соглашаетесь с условиями настоящего Пользовательского соглашения. '
        'Если вы не согласны с каким-либо пунктом, прекратите использование и удалите Приложение.',
  ),
  _LegalSection(
    '2. Назначение и лицензия',
    'Ritm предоставляется бесплатно для личного планирования рабочих смен, учёта доходов, расходов и финансовых целей по принципу «как есть» (as is). '
        'Расчёты Приложения не являются официальными бухгалтерскими или зарплатными ведомостями.',
  ),
  _LegalSection(
    '3. Информационный характер расчётов',
    'Все показатели — включая прогноз дохода, расчёт часов, переработок, налогов, целей, подушки безопасности и конвертацию валют — '
        'носят справочно-информационный характер. Ritm не является банком, работодателем, налоговым или юридическим консультантом.',
  ),
  _LegalSection(
    '4. Курсы валют',
    'Справочные курсы загружаются из внешних публичных API и кэшируются на устройстве до 24 часов. '
        'При отсутствии связи или сбое API используются последние сохранённые или базовые значения.',
  ),
  _LegalSection(
    '5. Сохранность данных на устройстве',
    'Поскольку все записи хранятся только локально на телефоне, ответственность за создание зашифрованных резервных копий (.ritm.json), сохранность пароля от них, '
        'блокировку экрана и последствия сброса/утери устройства несёт пользователь.',
  ),
  _LegalSection(
    '6. Ограничение ответственности',
    'Разработчик не несёт ответственности за прямые или косвенные убытки, возникшие вследствие финансовых или трудовых решений, '
        'принятых на основе расчётов Приложения, сбоев внешних сервисов курсов валют или потери данных на устройстве.',
  ),
  _LegalSection(
    '7. Обновления соглашения',
    'Актуальная редакция всегда доступна внутри Приложения в разделе «Ещё → Обучение и документы».',
  ),
  _LegalSection(
    '8. Контакты',
    'Связаться с разработчиком можно через страницу приложения в магазине (RuStore) или репозиторий проекта.',
  ),
];
