import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session_controller.dart';
import '../../shared/hue/hue_kit.dart';
import '../../shared/mouth.dart';
import 'planner_widgets.dart';

/// What every language has a card for, in this order.
const _english = [
  'Hello',
  'Thank you',
  'How much?',
  'Not spicy',
  'Delicious',
  'Where is the toilet?',
];

/// How it is written, then how it sounds.
typedef _Phrase = (String, String);

const Map<String, ({String sub, List<_Phrase> words})> phrasebook = {
  'Thai': (
    sub: 'Tap a card. End with kha if you are a woman, khrap if you are a man.',
    words: [
      ('สวัสดี', 'sa-wat-dee'),
      ('ขอบคุณ', 'khop-khun'),
      ('เท่าไหร่', 'tao-rai'),
      ('ไม่เผ็ด', 'mai phet'),
      ('อร่อย', 'a-roi'),
      ('ห้องน้ำอยู่ที่ไหน', 'hong-nam yoo tee-nai'),
    ],
  ),
  'Indonesian': (
    sub: 'Tap a card. People answer a smile and a "terima kasih" everywhere.',
    words: [
      ('Halo', 'ha-lo'),
      ('Terima kasih', 'te-ree-ma ka-see'),
      ('Berapa harganya?', 'be-ra-pa har-ga-nya'),
      ('Tidak pedas', 'tee-dak pe-das'),
      ('Enak', 'eh-nak'),
      ('Di mana toilet?', 'dee ma-na toy-let'),
    ],
  ),
  'Malay': (
    sub: 'Tap a card. English works in most places, and Malay gets a smile.',
    words: [
      ('Helo', 'he-lo'),
      ('Terima kasih', 'te-ree-ma ka-see'),
      ('Berapa harganya?', 'be-ra-pa har-ga-nya'),
      ('Tak pedas', 'tak pe-das'),
      ('Sedap', 'se-dap'),
      ('Tandas di mana?', 'tan-das dee ma-na'),
    ],
  ),
  'Vietnamese': (
    sub: 'Tap a card. Tones matter, so say it slowly and point.',
    words: [
      ('Xin chào', 'sin chow'),
      ('Cảm ơn', 'gahm uhn'),
      ('Bao nhiêu tiền?', 'bow nyew tee-en'),
      ('Không cay', 'khome kai'),
      ('Ngon quá', 'ngon kwa'),
      ('Nhà vệ sinh ở đâu?', 'nya veh sin uh dow'),
    ],
  ),
  'Japanese': (
    sub: 'Tap a card. A small nod goes with every one of them.',
    words: [
      ('こんにちは', 'kon-nee-chee-wa'),
      ('ありがとうございます', 'a-ree-ga-toh go-zai-mas'),
      ('いくらですか', 'ee-koo-ra des-ka'),
      ('辛くしないでください', 'ka-ra-koo shi-nai-de koo-da-sai'),
      ('おいしい', 'oy-shee'),
      ('トイレはどこですか', 'toy-re wa do-ko des-ka'),
    ],
  ),
  'Korean': (
    sub: 'Tap a card. These are the polite forms, right for anyone you meet.',
    words: [
      ('안녕하세요', 'an-nyeong ha-se-yo'),
      ('감사합니다', 'gam-sa-ham-ni-da'),
      ('얼마예요?', 'eol-ma-ye-yo'),
      ('안 맵게 해 주세요', 'an maep-ge hae ju-se-yo'),
      ('맛있어요', 'ma-shi-sseo-yo'),
      ('화장실이 어디예요?', 'hwa-jang-shi-ri eo-di-ye-yo'),
    ],
  ),
  'Nepali': (
    sub: 'Tap a card. Put your palms together for namaste.',
    words: [
      ('नमस्ते', 'na-mas-te'),
      ('धन्यवाद', 'dhan-ya-baad'),
      ('कति हो?', 'ka-ti ho'),
      ('पिरो नहाल्नुहोस्', 'pi-ro na-haal-nu-hos'),
      ('मीठो छ', 'mee-tho cha'),
      ('शौचालय कहाँ छ?', 'shau-chaa-la-ya ka-haa cha'),
    ],
  ),
  'Filipino': (
    sub: 'Tap a card. Add po at the end to be polite.',
    words: [
      ('Kumusta', 'koo-moos-ta'),
      ('Salamat', 'sa-la-mat'),
      ('Magkano?', 'mag-ka-no'),
      ('Hindi maanghang', 'hin-dee ma-ang-hang'),
      ('Masarap', 'ma-sa-rap'),
      ('Nasaan ang CR?', 'na-sa-an ang see-ar'),
    ],
  ),
  'Hindi': (
    sub: 'Tap a card. Add ji after a name to be polite.',
    words: [
      ('नमस्ते', 'na-mas-te'),
      ('धन्यवाद', 'dhan-ya-vaad'),
      ('कितने का है?', 'kit-ne kaa hai'),
      ('तीखा नहीं', 'tee-khaa na-heen'),
      ('स्वादिष्ट', 'svaa-disht'),
      ('टॉयलेट कहाँ है?', 'toy-let ka-haan hai'),
    ],
  ),
  'Malayalam': (
    sub: 'Tap a card. Any try at Malayalam makes friends in Kerala.',
    words: [
      ('നമസ്കാരം', 'na-mas-kaa-ram'),
      ('നന്ദി', 'nan-di'),
      ('എത്രയാ?', 'eth-ra-yaa'),
      ('എരിവ് വേണ്ട', 'e-ri-vu ven-da'),
      ('നല്ല രുചി', 'nal-la ru-chi'),
      ('ടോയ്‌ലറ്റ് എവിടെയാ?', 'toy-let e-vi-de-yaa'),
    ],
  ),
  'French': (
    sub: 'Tap a card. Say bonjour before anything else.',
    words: [
      ('Bonjour', 'bon-zhoor'),
      ('Merci', 'mair-see'),
      ('C\'est combien ?', 'say kom-byan'),
      ('Pas épicé', 'pa ay-pee-say'),
      ('Délicieux', 'day-lee-syuh'),
      ('Où sont les toilettes ?', 'oo son lay twa-let'),
    ],
  ),
  'Russian': (
    sub: 'Tap a card. Widely spoken in Kazakhstan, beside Kazakh.',
    words: [
      ('Здравствуйте', 'zdra-stvooy-tye'),
      ('Спасибо', 'spa-see-ba'),
      ('Сколько стоит?', 'skol-ka sto-it'),
      ('Не остро', 'nye os-tra'),
      ('Вкусно', 'fkoos-na'),
      ('Где туалет?', 'gdye too-a-lyet'),
    ],
  ),
  'Mandarin': (
    sub: 'Tap a card. The tones matter, so show the card too.',
    words: [
      ('你好', 'nee how'),
      ('谢谢', 'shyeh-shyeh'),
      ('多少钱？', 'dwor-shao chyen'),
      ('不要辣', 'boo yao laa'),
      ('好吃', 'how chr'),
      ('洗手间在哪里？', 'shee-show-jyen dzai naa-lee'),
    ],
  ),
  'Georgian': (
    sub: 'Tap a card. A gamarjoba opens every door.',
    words: [
      ('გამარჯობა', 'ga-mar-jo-ba'),
      ('მადლობა', 'mad-lo-ba'),
      ('რა ღირს?', 'ra ghirs'),
      ('ცხარე არ მინდა', 'tskha-re ar min-da'),
      ('გემრიელია', 'gem-ri-e-li-a'),
      ('სად არის ტუალეტი?', 'sad a-ris too-a-le-ti'),
    ],
  ),
  'Armenian': (
    sub: 'Tap a card. Merci works for thank you as well.',
    words: [
      ('Բարև', 'ba-rev'),
      ('Շնորհակալություն', 'shnor-ha-ka-loo-tyoon'),
      ('Ի՞նչ արժե', 'inch ar-zheh'),
      ('Կծու չլինի', 'ktsoo chlee-nee'),
      ('Համեղ է', 'ha-megh eh'),
      ('Որտե՞ղ է զուգարանը', 'vor-tegh eh zoo-ga-ra-nuh'),
    ],
  ),
  'Azerbaijani': (
    sub: 'Tap a card. Salam is hello, as in many places.',
    words: [
      ('Salam', 'sa-lam'),
      ('Təşəkkür edirəm', 'ta-shak-kur e-dee-ram'),
      ('Neçəyədir?', 'ne-cha-ya-dir'),
      ('Acı olmasın', 'a-juh ol-ma-suhn'),
      ('Dadlıdır', 'dad-luh-duhr'),
      ('Tualet haradadır?', 'too-a-let ha-ra-da-duhr'),
    ],
  ),
  'Sinhala': (
    sub: 'Tap a card. In Jaffna and on the east coast, pick Tamil instead.',
    words: [
      ('ආයුබෝවන්', 'aa-yu-bo-wan'),
      ('ස්තූතියි', 'sthoo-thee-yi'),
      ('කීයද?', 'kee-ya-da'),
      ('සැර නැතුව', 'sa-ra na-thu-wa'),
      ('රසයි', 'ra-sa-yi'),
      ('වැසිකිළිය කොහෙද?', 'wa-si-ki-li-ya ko-he-da'),
    ],
  ),
  'Tamil': (
    sub: 'Tap a card. Spoken in the north and east of Sri Lanka too.',
    words: [
      ('வணக்கம்', 'va-nak-kam'),
      ('நன்றி', 'nan-dri'),
      ('எவ்வளவு?', 'ev-va-la-vu'),
      ('காரம் வேண்டாம்', 'kaa-ram ven-daam'),
      ('சுவையாக இருக்கு', 'su-vai-yaa-ga i-ruk-ku'),
      ('கழிப்பறை எங்கே?', 'ka-zhip-pa-rai en-ge'),
    ],
  ),
  'Cantonese': (
    sub: 'Tap a card. M goi is thank you for a service, and please.',
    words: [
      ('你好', 'nay ho'),
      ('唔該', 'm goi'),
      ('幾多錢？', 'gay daw cheen'),
      ('唔辣', 'm laat'),
      ('好食', 'ho sik'),
      ('廁所喺邊？', 'chee-saw hai been'),
    ],
  ),
};

/// The voices that can say it, best first.
const voices = {
  'Thai': ['th-TH'],
  'Indonesian': ['id-ID'],
  'Malay': ['ms-MY'],
  'Vietnamese': ['vi-VN'],
  'Japanese': ['ja-JP'],
  'Korean': ['ko-KR'],
  'Nepali': ['ne-NP'],
  'Filipino': ['fil-PH', 'tl-PH'],
  'Hindi': ['hi-IN'],
  'Malayalam': ['ml-IN'],
  'French': ['fr-FR'],
  'Russian': ['ru-RU'],
  'Mandarin': ['zh-CN'],
  'Georgian': ['ka-GE'],
  'Armenian': ['hy-AM'],
  'Azerbaijani': ['az-AZ'],
  'Sinhala': ['si-LK'],
  'Tamil': ['ta-LK', 'ta-IN'],
  'Cantonese': ['yue-HK', 'zh-HK'],
};

/// What people speak where the trip goes.
const _spoken = {
  'Thailand': 'Thai',
  'Indonesia': 'Indonesian',
  'Bali': 'Indonesian',
  'Malaysia': 'Malay',
  'Vietnam': 'Vietnamese',
  'Japan': 'Japanese',
  'Korea': 'Korean',
  'South Korea': 'Korean',
  'Nepal': 'Nepali',
  'Philippines': 'Filipino',
  'Andaman': 'Hindi',
  'India': 'Hindi',
  'Kerala': 'Malayalam',
  'Mauritius': 'French',
  'Kazakhstan': 'Russian',
  'Macao': 'Cantonese',
  'China': 'Mandarin',
  'Georgia': 'Georgian',
  'Armenia': 'Armenian',
  'Azerbaijan': 'Azerbaijani',
  'Sri Lanka': 'Sinhala',
};

const _key = 'say_it';

/// The language picked by hand, and the country it was picked for: the next
/// trip starts with its own language again.
final sayItProvider =
    AsyncNotifierProvider<SayItChoice, ({String country, String language})?>(
      SayItChoice.new,
    );

class SayItChoice extends AsyncNotifier<({String country, String language})?> {
  @override
  Future<({String country, String language})?> build() async {
    try {
      final saved = await ref.read(secureStorageProvider).read(key: _key);
      final parts = (saved ?? '').split('|');
      if (parts.length != 2 || !phrasebook.containsKey(parts[1])) return null;
      return (country: parts[0], language: parts[1]);
    } catch (_) {
      return null;
    }
  }

  Future<void> pick(String country, String language) async {
    state = AsyncData((country: country, language: language));
    try {
      await ref
          .read(secureStorageProvider)
          .write(key: _key, value: '$country|$language');
    } catch (_) {
      // It holds until the app closes.
    }
  }
}

/// A few words to say there. The language in the title can be changed.
class SayIt extends ConsumerWidget {
  const SayIt({super.key, required this.country});
  final String country;

  Future<void> _change(BuildContext context, WidgetRef ref, String now) async {
    final picked = await showHueSheet<String>(
      context,
      title: 'Say it in',
      sub: 'Pick a language for the cards.',
      builder: (c, _) => HueChipWrap(
        options: phrasebook.keys.toList(),
        isSelected: (l) => l == now,
        onTap: (l) => Navigator.of(c).pop(l),
      ),
    );
    if (picked != null) {
      await ref.read(sayItProvider.notifier).pick(country, picked);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choice = ref.watch(sayItProvider).asData?.value;
    final language = choice?.country == country
        ? choice!.language
        : _spoken[country] ?? choice?.language ?? 'Thai';
    final book = phrasebook[language]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: 'Say it in $language. Change the language',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _change(context, ref, language),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Say it in', style: Hue.display(21)),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
                    decoration: BoxDecoration(
                      color: Hue.blush,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(language, style: Hue.display(19, color: Hue.rust)),
                        Icon(
                          Icons.expand_more_rounded,
                          size: 20,
                          color: Hue.rust,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        HueSwap(
          id: language,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                book.sub,
                style: Hue.body(13, color: Hue.muted, height: 1.4),
              ),
              const SizedBox(height: 10),
              HueRail(
                height: 136,
                children: [
                  for (final (i, w) in book.words.indexed)
                    _FlipCard(
                      key: ValueKey(w.$1),
                      word: (_english[i], w.$1, w.$2),
                      language: language,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FlipCard extends ConsumerStatefulWidget {
  const _FlipCard({super.key, required this.word, required this.language});
  final (String, String, String) word;
  final String language;

  @override
  ConsumerState<_FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends ConsumerState<_FlipCard> {
  bool _turned = false;
  bool _speaking = false;
  late final Mouth _mouth = ref.read(mouthProvider);

  @override
  void dispose() {
    if (_speaking) {
      _speaking = false;
      _mouth.stop();
    }
    super.dispose();
  }

  void _listen() {
    HapticFeedback.selectionClick();
    if (_speaking) {
      _mouth.stop();
      return;
    }
    // How it is written comes along, to read or to show.
    setState(() => _turned = _speaking = true);
    _mouth.say(
      widget.word.$2,
      language: widget.language,
      tags: voices[widget.language]!,
      onOver: (problem) {
        if (!mounted) return;
        setState(() => _speaking = false);
        if (problem.isNotEmpty) hueToast(context, problem);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final (english, local, sound) = widget.word;
    // Long ones and big letters shrink to fit the card.
    Widget fit(Widget child) => FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(width: 126, child: child),
    );
    return SizedBox(
      width: 150,
      child: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              button: true,
              label: _turned
                  ? '$english: $sound'
                  : '$english. Tap for how to say it',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _turned = !_turned);
                },
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: _turned ? 1 : 0),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 320),
                  curve: Curves.easeInOut,
                  builder: (_, t, _) {
                    final back = t > 0.5;
                    return Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0012)
                        ..rotateY((back ? t - 1 : t) * 3.14159),
                      child: Container(
                        // The button has its room at the bottom.
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 46),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: back ? Hue.panel : Hue.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: back ? Hue.panel : Hue.line),
                          boxShadow: Hue.cardShadow,
                        ),
                        child: back
                            ? fit(
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      sound,
                                      textAlign: TextAlign.center,
                                      style: Hue.body(
                                        16,
                                        weight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      local,
                                      textAlign: TextAlign.center,
                                      style: Hue.body(14, color: Hue.peach),
                                    ),
                                  ],
                                ),
                              )
                            : fit(
                                Text(
                                  english,
                                  textAlign: TextAlign.center,
                                  style: Hue.display(18),
                                ),
                              ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Center(
              child: Semantics(
                button: true,
                label: _speaking
                    ? 'Stop'
                    : 'Listen to $english in ${widget.language}',
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _listen,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(8, 3, 10, 3),
                        decoration: BoxDecoration(
                          color: _speaking ? Hue.brick : Hue.brandSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _speaking
                                  ? Icons.stop_rounded
                                  : Icons.volume_up_rounded,
                              size: 16,
                              color: _speaking ? Colors.white : Hue.link,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _speaking ? 'Stop' : 'Listen',
                              style: Hue.body(
                                12,
                                weight: FontWeight.w700,
                                color: _speaking ? Colors.white : Hue.link,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
