"""Real covers for the built-in catalog → cdn/covers/<id>.jpg (served by jsDelivr).

Source: the lead image of the book's Wikipedia article (usually the first
edition cover — public domain for these classics). English Wikipedia first,
Russian Wikipedia as fallback. Run: python tool/fetch_covers.py [ids...]
"""
import io
import json
import os
import sys
import urllib.parse
import urllib.request

from PIL import Image

UA = {"User-Agent": "Makhzan/1.0 (book cover fetcher; contact via github.com/sattorovwv-oss/Makhzan)"}

# id: (English Wikipedia title, Russian Wikipedia title)
BOOKS = {
    "crime": ("Crime and Punishment", "Преступление и наказание"),
    "karamazov": ("The Brothers Karamazov", "Братья Карамазовы"),
    "idiot": ("The Idiot", "Идиот (роман)"),
    "underground": ("Notes from Underground", "Записки из подполья"),
    "white_nights": ("White Nights (short story)", "Белые ночи (повесть)"),
    "anna": ("Anna Karenina", "Анна Каренина"),
    "war_peace": ("War and Peace", "Война и мир"),
    "ivan_ilyich": ("The Death of Ivan Ilyich", "Смерть Ивана Ильича"),
    "onegin": ("Eugene Onegin", "Евгений Онегин"),
    "captain_daughter": ("The Captain's Daughter", "Капитанская дочка"),
    "dead_souls": ("Dead Souls", "Мёртвые души"),
    "overcoat": ("The Overcoat", "Шинель (повесть)"),
    "hero": ("A Hero of Our Time", "Герой нашего времени"),
    "fathers_sons": ("Fathers and Sons (novel)", "Отцы и дети (роман)"),
    "lady_dog": ("The Lady with the Dog", "Дама с собачкой"),
    "cherry": ("The Cherry Orchard", "Вишнёвый сад"),
    "anthology_tg": ("Rudaki", "Рудаки"),
    "rubaiyat": ("Rubaiyat of Omar Khayyam", "Рубаи"),
    "shahnameh": ("Shahnameh", "Шахнаме"),
    "gulistan": ("Gulistan of Sa'di", "Гулистан"),
    "masnavi": ("Masnavi", "Маснави"),
    "pride": ("Pride and Prejudice", "Гордость и предубеждение"),
    "gatsby": ("The Great Gatsby", "Великий Гэтсби"),
    "jane_eyre": ("Jane Eyre", "Джейн Эйр"),
    "frankenstein": ("Frankenstein", "Франкенштейн, или Современный Прометей"),
    "dorian": ("The Picture of Dorian Gray", "Портрет Дориана Грея"),
    "wuthering": ("Wuthering Heights", "Грозовой перевал"),
    "little_women": ("Little Women", "Маленькие женщины"),
    "monte_cristo": ("The Count of Monte Cristo", "Граф Монте-Кристо"),
    "miserables": ("Les Misérables", "Отверженные"),
    "sherlock": ("The Adventures of Sherlock Holmes", "Приключения Шерлока Холмса"),
    "dracula": ("Dracula", "Дракула"),
    "alice": ("Alice's Adventures in Wonderland", "Алиса в Стране чудес"),
    "treasure": ("Treasure Island", "Остров сокровищ"),
    "metamorphosis": ("The Metamorphosis", "Превращение"),
    "meditations": ("Meditations", "Размышления (Марк Аврелий)"),
    "art_of_war": ("The Art of War", "Искусство войны"),
    "prince": ("The Prince", "Государь"),
    "zarathustra": ("Thus Spoke Zarathustra", "Так говорил Заратустра"),
}


def get(url, timeout=30):
    import time
    import urllib.error
    for attempt in range(6):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=timeout) as r:
                data = r.read()
            time.sleep(1.5)
            return data
        except urllib.error.HTTPError as e:
            if e.code != 429:
                raise
            time.sleep(10 * (attempt + 1))
    raise RuntimeError("rate limited")


def lead_image(lang, title):
    q = urllib.parse.urlencode({
        "action": "query", "titles": title, "prop": "pageimages", "piprop": "thumbnail",
        "pithumbsize": 700, "format": "json", "redirects": 1,
    })
    d = json.loads(get(f"https://{lang}.wikipedia.org/w/api.php?{q}"))
    for p in d["query"]["pages"].values():
        t = p.get("thumbnail", {}).get("source")
        if t:
            return t
    return None


def main():
    out = os.path.join("cdn", "covers")
    os.makedirs(out, exist_ok=True)
    only = set(sys.argv[1:])
    for bid, (en, ru) in BOOKS.items():
        if only and bid not in only:
            continue
        path = os.path.join(out, bid + ".jpg")
        if os.path.exists(path) and not only:
            print(bid, "exists")
            continue
        try:
            url = lead_image("en", en) or lead_image("ru", ru)
            if not url:
                print(bid, "NO IMAGE", flush=True)
                continue
            img = Image.open(io.BytesIO(get(url))).convert("RGB")
            w, h = img.size
            # Book-cover proportion 2:3 — crop the centre if the image is wide.
            if w / h > 0.8:
                nw = int(h * 2 / 3)
                img = img.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
            img.thumbnail((500, 750), Image.LANCZOS)
            img.save(path, "JPEG", quality=86, optimize=True)
            print(bid, "ok", img.size, url.split("/")[-1][:60], flush=True)
        except Exception as e:  # noqa: BLE001
            print(bid, "FAIL", e, flush=True)


if __name__ == "__main__":
    main()
