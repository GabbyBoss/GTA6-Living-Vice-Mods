"""GTA VI / Leonida Universe Lore Database, Pre-TTS Real-World Leak Sanitizer, and Semantic Anti-Repeat Engine.

Ensures radio scripts strictly stay inside the GTA universe (Vice City, Leonida, Port Gellhorn,
Weazel News, Lifeinvader, eCola, Sprunk, Cluckin' Bell, Burger Shot, etc.), while preserving
real song titles and artist names from the user's music library.
"""
import re
from typing import Iterable, List, Tuple

# Verified GTA VI / GTA Universe Knowledge Base
LORE_DB = {
    "cities_states": [
        "Вайс-Сити", "Леонида", "Порт-Геллхорн", "Амброзия",
        "Лос-Сантос", "Либерти-Сити", "Сан-Андреас",
    ],
    "districts_landmarks": [
        "Вайс-Бич", "Оушен-Бич", "Оушен-Драйв", "Грассриверс",
        "гора Калага", "Леонида-Кис", "Старфиш-Айленд",
        "Ла-Перль", "Маленькая Куба", "Вайс-Порт",
    ],
    "media": ["Weazel News", "Уизел Ньюз", "Lifeinvader", "Лайфинвейдер", "Блитер"],
    "brands_companies": [
        "eCola", "иКола", "Sprunk", "Спранк", "Cluckin' Bell", "Клакин Белл",
        "Burger Shot", "Бургер Шот", "Pißwasser", "Писвассер",
        "Ammu-Nation", "Амму-Нация", "Maze Bank", "Мейз Банк", "Bean Machine",
    ],
    "car_brands": [
        "Пегасси", "Гротти", "Декласс", "Вапид", "Бравадо",
        "Бенефактор", "Пфистер", "Убермахт", "Койл", "Карин",
    ],
    "services": [
        "полиция Вайс-Сити", "береговая охрана Леониды",
        "мэрия Вайс-Сити", "служба спасения Леониды",
    ],
}

# Real-world leaks (Russian stems/declensions + English/translit) -> GTA-universe replacements
# Ordered from multi-word phrases to single stems.
_REAL_TO_GTA: List[Tuple[str, str]] = [
    # Real cities / US states / countries
    (r'(?i)\bмайам[а-яё]*\b|\bmiami\b', 'Вайс-Сити'),
    (r'(?i)\bфлорид(?:а|ы|е|у|ой|ою)\b|\bflorida\b', 'Леонида'),
    (r'(?i)\bфлоридск[а-яё]+\b', 'леонидский'),
    (r'(?i)\bнью[-\s]?йорк[а-яё]*\b|\bnew\s+york\b', 'Либерти-Сити'),
    (r'(?i)\bлос[-\s]?анджелес[а-яё]*\b|\blos\s+angeles\b', 'Лос-Сантос'),
    (r'(?i)\bкалифорни[а-яё]*\b|\bcalifornia\b', 'Сан-Андреас'),
    (r'(?i)\bмоскв[а-яё]*\b|\bмосковск[а-яё]*\b|\bmoscow\b', 'Вайс-Сити'),
    (r'(?i)\bсанкт[-\s]?петербург[а-яё]*\b|\bпитер[а-яё]*\b', 'Порт-Геллхорн'),
    (r'(?i)\bросси[а-яё]*\b|\brussia\b', 'Леонида'),
    (r'(?i)\bсша\b|\bамерик[а-яё]*\b|\busa\b|\bunited\s+states\b', 'штат Леонида'),
    (r'(?i)\bчикаг[а-яё]*\b|\bлас[-\s]?вегас[а-яё]*\b|\bвегас[а-яё]*\b', 'Лас-Вентурас'),
    (r'(?i)\bлондон[а-яё]*\b|\bпариж[а-яё]*\b|\bдуба[а-яё]*\b', 'Либерти-Сити'),
    # Social networks / tech / real brands
    (r'(?i)\bинстаграм[а-яё]*\b|\bинст[аеуы]\b|\binstagram\b', 'Лайфинвейдер'),
    (r'(?i)\bтик[-\s]?ток[а-яё]*\b|\btiktok\b', 'Лайфинвейдер'),
    (r'(?i)\bютуб[а-яё]*\b|\byoutube\b', 'Лайфинвейдер'),
    (r'(?i)\bтелеграм[а-яё]*\b|\bтг\b|\btelegram\b', 'Блитер'),
    (r'(?i)\bвконтакте\b|\bфейсбук[а-яё]*\b|\bfacebook\b|\btwitter\b|\bтвиттер[а-яё]*\b', 'Лайфинвейдер'),
    (r'(?i)\bгугл[а-яё]*\b|\bgoogle\b|\bяндекс\s*такси\b', 'городская сеть'),
    (r'(?i)\bайфон[а-яё]*\b|\biphone\b|\bapple\b|\bэппл\b', 'Айфрут'),
    (r'(?i)\bкока[-\s]?кол[а-яё]*\b|\bcoca[-\s]?cola\b', 'иКола'),
    (r'(?i)\bпепси\b|\bpepsi\b', 'Спранк'),
    (r'(?i)\bмакдональдс[а-яё]*\b|\bмакдак[а-яё]*\b|\bmcdonald[\'’]?s?\b|\bбургер\s*кинг[а-яё]*\b', 'Бургер Шот'),
    (r'(?i)\bkfc\b|\bкфс\b', 'Клакин Белл'),
    (r'(?i)\bстарбакс[а-яё]*\b|\bstarbucks\b', 'Бин Машин'),
    (r'(?i)\bубер[а-яё]*\b|\buber\b', 'такси Вайс-Сити'),
    # Real car brands -> GTA car brands
    (r'(?i)\bтесл[а-яё]*\b|\btesla\b', 'Койл'),
    (r'(?i)\bферрари\b|\bferrari\b', 'Гротти'),
    (r'(?i)\bламборгини\b|\bламб[ауы]\b|\blamborghini\b', 'Пегасси'),
    (r'(?i)\bбмв\b|\bbmw\b', 'Убермахт'),
    (r'(?i)\bмерседес[а-яё]*\b|\bmercedes\b', 'Бенефактор'),
    (r'(?i)\bпорше\b|\bporsche\b', 'Пфистер'),
    (r'(?i)\bтойот[а-яё]*\b|\btoyota\b', 'Карин'),
    (r'(?i)\bфорд[а-яё]*\b|\bford\b', 'Вапид'),
    (r'(?i)\bшевроле\b|\bchevrolet\b', 'Декласс'),
    # Real media / agencies
    (r'(?i)\bcnn\b|\bbbc\b|\bfox\s*news\b', 'Уизел Ньюз'),
    (r'(?i)\bфбр\b|\bfbi\b', 'ФИБ'),
    (r'(?i)\bцру\b|\bcia\b', 'ЦУР'),
]

# Russian stopwords ignored during semantic similarity check
_STOPWORDS = {
    'и', 'в', 'во', 'не', 'что', 'он', 'на', 'я', 'с', 'со', 'как', 'а', 'то', 'все', 'всё',
    'она', 'так', 'его', 'но', 'да', 'ты', 'к', 'у', 'же', 'вы', 'за', 'бы', 'по', 'только',
    'её', 'мне', 'было', 'вот', 'от', 'меня', 'ещё', 'еще', 'нет', 'о', 'из', 'ему', 'теперь',
    'когда', 'даже', 'ну', 'вдруг', 'ли', 'если', 'уже', 'или', 'ни', 'быть', 'был', 'него',
    'до', 'вас', 'нибудь', 'опять', 'уж', 'вам', 'ведь', 'там', 'потом', 'себя', 'ничего',
    'ей', 'может', 'они', 'тут', 'где', 'есть', 'надо', 'ней', 'для', 'мы', 'тебя', 'их',
    'чем', 'была', 'сам', 'чтоб', 'без', 'будто', 'чего', 'раз', 'тоже', 'себе', 'под',
    'будет', 'ж', 'тогда', 'кто', 'этот', 'того', 'потому', 'этого', 'какой', 'совсем',
    'ним', 'здесь', 'этом', 'один', 'почти', 'мой', 'тем', 'чтобы', 'нее', 'сейчас', 'были',
    'куда', 'зачем', 'всех', 'никогда', 'можно', 'при', 'наконец', 'два', 'об', 'другой',
    'хоть', 'после', 'над', 'больше', 'тот', 'через', 'эти', 'нас', 'про', 'всего', 'них',
    'какая', 'много', 'разве', 'три', 'эту', 'моя', 'впрочем', 'хорошо', 'свою', 'этой',
    'перед', 'иногда', 'лучше', 'чуть', 'том', 'нельзя', 'такой', 'им', 'более', 'всегда',
    'конечно', 'всю', 'между', 'это', 'просто', 'вайс', 'сити', 'леонида', 'леониды', 'леониде',
    'антон', 'настя', 'насть', 'эфир', 'эфире', 'волна', 'волне', 'трек', 'песня', 'радио',
}


def sanitize_gta_lore(text: str, exempt_phrases: Iterable[str] = ()) -> Tuple[str, List[str]]:
    """Replace any real-world city/country/brand leaks with GTA-universe equivalents.

    Exempts exact track titles & artist names so music announcements stay 100% accurate.
    Returns (cleaned_text, list_of_detected_leaks).
    """
    if not text:
        return text, []

    placeholders = {}
    work = text
    for idx, phrase in enumerate(exempt_phrases):
        p = (phrase or '').strip()
        if len(p) >= 2 and p.lower() in work.lower():
            token = f'__EXEMPT_{idx}__'
            # Preserve exact original substring case
            work = re.sub(re.escape(p), lambda m, tk=token: placeholders.setdefault(tk, m.group(0)) and tk, work, flags=re.I)

    leaks: List[str] = []
    for pat, repl in _REAL_TO_GTA:
        def _sub(m, r=repl):
            leaks.append(m.group(0))
            return r
        work = re.sub(pat, _sub, work)

    for token, orig in placeholders.items():
        work = work.replace(token, orig)

    return work, leaks


def _content_stems(text: str) -> set:
    words = re.findall(r'[а-яёa-z0-9]{3,}', (text or '').lower().replace('ё', 'е'))
    stems = set()
    for w in words:
        if w in _STOPWORDS:
            continue
        # Lightweight Russian stemmer (prefix 5 chars for long words)
        stems.add(w[:5] if len(w) > 5 else w)
    return stems


def semantic_similarity(text_a: str, text_b: str) -> float:
    sa = _content_stems(text_a)
    sb = _content_stems(text_b)
    if not sa or not sb:
        return 0.0
    inter = len(sa & sb)
    if inter < 2:
        return 0.0
    denom = min(len(sa), len(sb))
    return inter / float(denom) if denom else 0.0


def is_semantically_repetitive(candidate: str, recent_texts: Iterable[str], threshold: float = 0.36) -> bool:
    """Returns True if candidate repeats the same idea/topic as any recent broadcast."""
    for prev in recent_texts:
        if semantic_similarity(candidate, prev) >= threshold:
            return True
    return False
