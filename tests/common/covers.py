"""Draws the covers of the invented albums in music.py. Each cover is a function with a drawing area
of 1000 x 1000 units."""
import io
import math
import random
from functools import lru_cache

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

SIZE = 1000
FONTS = "/System/Library/Fonts/"


def text(draw, position, words, size, color, font="Supplemental/Futura.ttc", index=0, anchor="la", spacing=0):
    face = ImageFont.truetype(FONTS + font, size, index=index)
    if not spacing:
        draw.text(position, words, color, face, anchor)
        return
    x, y = position
    for letter in words:
        draw.text((x, y), letter, color, face, anchor)
        x += draw.textlength(letter, face) + spacing


def gradient(top, bottom):
    """A vertical change from one color to the other."""
    column = Image.new("RGB", (1, SIZE))
    for y in range(SIZE):
        part = y / SIZE
        column.putpixel((0, y), tuple(round(a + (b - a) * part) for a, b in zip(top, bottom)))
    return column.resize((SIZE, SIZE))


def harbour_lights():
    image = gradient((18, 32, 66), (226, 108, 74))
    draw = ImageDraw.Draw(image)
    draw.ellipse((380, 400, 620, 640), (255, 214, 140))
    draw.rectangle((0, 600, SIZE, SIZE), (20, 34, 62))
    rng = random.Random(4)
    for x in range(30, SIZE, 68):
        height = rng.randint(30, 130)
        draw.rectangle((x - 24, 600 - height, x + 24, 600), (14, 22, 44))
        color = rng.choice([(255, 210, 120), (255, 160, 90), (250, 240, 200)])
        draw.ellipse((x - 7, 600 - height + 14, x + 7, 600 - height + 28), color)
        for y in range(620, 620 + rng.randint(60, 300), 16):
            width = 14 + (y - 620) // 14
            draw.rounded_rectangle((x - width, y, x + width, y + 5), 3, color)
    text(draw, (70, 60), "THE VELVET KITES", 52, (255, 236, 210), spacing=9)
    text(draw, (70, 128), "Harbour Lights", 88, (255, 236, 210), "Supplemental/SnellRoundhand.ttc", 1)
    return image


def night_bus_to_saturn():
    image = Image.new("RGB", (SIZE, SIZE), (16, 14, 34))
    draw = ImageDraw.Draw(image)
    rng = random.Random(9)
    for _ in range(170):
        x, y, r = rng.randrange(SIZE), rng.randrange(SIZE), rng.choice([1, 2, 2, 4])
        draw.ellipse((x - r, y - r, x + r, y + r), (230, 226, 255))
    rings = Image.new("RGBA", (SIZE, SIZE))
    ring_draw = ImageDraw.Draw(rings)
    for i, color in enumerate([(255, 126, 92), (255, 190, 104), (246, 232, 196), (94, 200, 190)]):
        r = 440 - i * 34
        ring_draw.ellipse((500 - r, 500 - r * .26, 500 + r, 500 + r * .26), outline=color, width=22)
    draw.ellipse((270, 270, 730, 730), (255, 160, 84))
    for i, color in enumerate([(240, 128, 80), (255, 190, 110), (232, 110, 84)]):
        band = Image.new("L", (SIZE, SIZE))
        ImageDraw.Draw(band).rectangle((0, 350 + i * 110, SIZE, 390 + i * 110), 255)
        disc = Image.new("L", (SIZE, SIZE))
        ImageDraw.Draw(disc).ellipse((270, 270, 730, 730), 255)
        image.paste(color, mask=ImageChops.multiply(band, disc))
    front = rings.crop((0, 500, SIZE, SIZE))
    back = rings.crop((0, 0, SIZE, 500))
    planet = image.crop((270, 270, 730, 500))
    mask = Image.new("L", (460, 230))
    ImageDraw.Draw(mask).ellipse((0, 0, 460, 460), 255)
    image.paste(back, (0, 0), back)
    image.paste(planet, (270, 270), mask)
    image.paste(front, (0, 500), front)
    image = image.rotate(-16, Image.BICUBIC, fillcolor=(16, 14, 34))
    draw = ImageDraw.Draw(image)
    text(draw, (500, 880), "NIGHT BUS TO SATURN", 58, (246, 232, 196), "Supplemental/DIN Condensed Bold.ttf", anchor="mm")
    text(draw, (500, 90), "TIN ROBOTS", 80, (255, 126, 92), "Supplemental/DIN Condensed Bold.ttf", anchor="mm")
    return image


def paper_mountains():
    image = Image.new("RGB", (SIZE, SIZE), (236, 230, 218))
    colors = [(188, 204, 206), (140, 170, 178), (92, 130, 146), (52, 88, 108), (28, 54, 72)]
    for layer, color in enumerate(colors):
        rng = random.Random(layer + 20)
        points, x = [(0, SIZE)], 0
        base = 470 + layer * 112
        while x < SIZE + 120:
            points.append((x, base - rng.randint(0, 210 - layer * 26)))
            x += rng.randint(80, 190)
        points += [(SIZE + 200, SIZE)]
        shadow = Image.new("L", (SIZE, SIZE))
        ImageDraw.Draw(shadow).polygon([(px, py - 12) for px, py in points], 110)
        image.paste((30, 40, 50), mask=shadow.filter(ImageFilter.GaussianBlur(16)))
        ImageDraw.Draw(image).polygon(points, color)
    draw = ImageDraw.Draw(image)
    draw.ellipse((690, 110, 830, 250), (226, 104, 78))
    text(draw, (70, 86), "Mira Falkenau", 74, (28, 54, 72), "Supplemental/Baskerville.ttc", 0)
    text(draw, (72, 170), "Paper Mountains", 50, (92, 130, 146), "Supplemental/Baskerville.ttc", 2)
    return image


def sunday_arcade():
    image = gradient((40, 6, 74), (214, 30, 130))
    draw = ImageDraw.Draw(image)
    for i in range(9):
        y = 250 + i * 36
        half = math.sqrt(max(0, 230 ** 2 - (y - 400) ** 2))
        draw.rectangle((500 - half, y, 500 + half, y + 32 - i * 3), (255, 214 - i * 16, 74 + i * 6))
    draw.rectangle((0, 610, SIZE, SIZE), (24, 6, 54))
    for i in range(-12, 13):
        draw.line((500 + i * 34, 610, 500 + i * 190, SIZE), (60, 226, 255), 4)
    for i in range(9):
        y = 610 + (i / 8) ** 2 * 390
        draw.line((0, y, SIZE, y), (60, 226, 255), 4)
    text(draw, (506, 146), "KILO BLUE", 150, (60, 226, 255), "Supplemental/Impact.ttf", anchor="mm")
    text(draw, (500, 140), "KILO BLUE", 150, (255, 255, 255), "Supplemental/Impact.ttf", anchor="mm")
    draw.rounded_rectangle((290, 872, 710, 984), 24, (24, 6, 54))
    text(draw, (500, 930), "sunday arcade", 76, (255, 214, 74), "Supplemental/Brush Script.ttf", anchor="mm")
    return image


def orange_season():
    image = Image.new("RGB", (SIZE, SIZE), (246, 178, 60))
    draw = ImageDraw.Draw(image)
    colors = [(122, 52, 32), (206, 84, 40), (240, 132, 46), (250, 214, 140)]
    for i, color in enumerate(colors * 2):
        r = 730 - i * 92
        draw.ellipse((500 - r, 1000 - r, 500 + r, 1000 + r), color)
    text(draw, (500, 120), "Orange Season", 122, (122, 52, 32), "Supplemental/Phosphate.ttc", 1, "mm")
    text(draw, (500, 206), "Orchard Street Five", 50, (122, 52, 32), anchor="mm")
    return image


def glass_garden():
    image = gradient((12, 46, 44), (6, 24, 30))
    rng = random.Random(12)
    for _ in range(34):
        layer = Image.new("RGBA", (SIZE, SIZE))
        draw = ImageDraw.Draw(layer)
        x, y, r, angle = rng.randrange(SIZE), rng.randrange(250, SIZE), rng.randint(90, 230), rng.random() * math.pi * 2
        color = rng.choice([(110, 220, 170), (66, 170, 160), (190, 240, 190), (250, 190, 200)])
        leaf = []
        for step in range(41):
            t = step / 40 * math.pi * 2
            px, py = math.cos(t) * r, math.sin(t) * r * .34 * (1 + math.cos(t) * .4)
            leaf.append((x + px * math.cos(angle) - py * math.sin(angle), y + px * math.sin(angle) + py * math.cos(angle)))
        draw.polygon(leaf, color + (74,), color + (190,))
        image.paste(layer, mask=layer)
    draw = ImageDraw.Draw(image)
    draw.rectangle((60, 60, 940, 940), outline=(220, 246, 226), width=4)
    text(draw, (500, 150), "GLASS GARDEN", 76, (232, 250, 236), "Supplemental/Copperplate.ttc", 0, "mm")
    text(draw, (500, 224), "Lumen Choir", 44, (160, 226, 190), "Supplemental/Copperplate.ttc", 0, "mm")
    return image


def desert_television():
    image = gradient((90, 190, 196), (250, 212, 150))
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 690, SIZE, SIZE), (214, 124, 70))
    draw.polygon([(0, 690), (120, 560), (330, 560), (420, 690)], (176, 86, 58))
    draw.polygon([(620, 690), (700, 500), (900, 500), (SIZE, 640), (SIZE, 690)], (176, 86, 58))
    draw.line((430, 380, 340, 230), (60, 40, 36), 10)
    draw.line((570, 380, 660, 230), (60, 40, 36), 10)
    draw.rounded_rectangle((250, 370, 750, 790), 46, (120, 66, 40))
    draw.rounded_rectangle((290, 410, 640, 750), 60, (24, 30, 34))
    for i in range(16):
        shade = 60 + (i * 53) % 150
        draw.rectangle((316, 436 + i * 18, 614, 446 + i * 18), (shade, shade + 24, shade + 30))
    for y in (470, 560):
        draw.ellipse((668, y, 722, y + 54), (236, 196, 130))
    draw.rectangle((290, 790, 320, 850), (60, 40, 36))
    draw.rectangle((680, 790, 710, 850), (60, 40, 36))
    text(draw, (500, 110), "DAKOTA PINES", 96, (120, 46, 34), "Supplemental/Rockwell.ttc", 2, "mm")
    text(draw, (500, 920), "Desert Television", 60, (90, 36, 28), "Supplemental/Rockwell.ttc", 0, "mm")
    return image


def the_tide_clock():
    image = Image.new("RGB", (SIZE, SIZE), (222, 226, 220))
    draw = ImageDraw.Draw(image)
    for i in range(26):
        y = 540 + i * 19
        points = [(x, y + math.sin(x / 70 + i * .7) * (6 + i * .7)) for x in range(-20, SIZE + 20, 10)]
        draw.line(points, (24, 62, 92), 5)
    draw.ellipse((250, 190, 750, 690), (222, 226, 220), (24, 62, 92), 14)
    for hour in range(12):
        angle = hour * math.pi / 6
        inner = 196 if hour % 3 else 176
        draw.line((500 + math.sin(angle) * inner, 440 - math.cos(angle) * inner,
                   500 + math.sin(angle) * 222, 440 - math.cos(angle) * 222), (24, 62, 92), 10)
    draw.line((500, 440, 600, 330), (24, 62, 92), 14)
    draw.line((500, 440, 430, 590), (206, 74, 58), 10)
    draw.ellipse((482, 422, 518, 458), (24, 62, 92))
    text(draw, (60, 60), "Oskar Winterfeld", 54, (24, 62, 92), "Supplemental/Didot.ttc", 0)
    text(draw, (940, 60), "The Tide Clock", 54, (206, 74, 58), "Supplemental/Didot.ttc", 1, "ra")
    return image


def electric_meadow():
    image = gradient((250, 236, 120), (112, 196, 96))
    draw = ImageDraw.Draw(image)
    rng = random.Random(31)
    for _ in range(260):
        x, height = rng.randrange(-20, SIZE + 20), rng.randint(160, 460)
        color = rng.choice([(38, 120, 76), (64, 156, 84), (24, 90, 66)])
        bend = rng.randint(-60, 60)
        draw.polygon([(x - 9, SIZE), (x + 9, SIZE), (x + bend, SIZE - height)], color)
    draw.polygon([(560, 180), (390, 520), (500, 520), (420, 840), (680, 430), (560, 430), (660, 180)], (255, 255, 255))
    draw.polygon([(545, 195), (375, 535), (485, 535), (405, 855), (665, 445), (545, 445), (645, 195)], (232, 62, 104))
    text(draw, (60, 50), "FERN & THE FOXES", 62, (24, 90, 66), "Supplemental/Arial Rounded Bold.ttf")
    text(draw, (60, 122), "electric meadow", 50, (232, 62, 104), "Supplemental/Arial Rounded Bold.ttf")
    return image


def room_12():
    image = Image.new("RGB", (SIZE, SIZE), (150, 34, 48))
    draw = ImageDraw.Draw(image)
    for x in range(0, SIZE, 100):
        draw.rectangle((x, 0, x + 48, SIZE), (138, 26, 42))
    draw.rectangle((280, 150, 720, SIZE), (70, 30, 24))
    for top, bottom in ((200, 520), (570, 940)):
        draw.rectangle((330, top, 670, bottom), (92, 42, 30), (50, 20, 18), 8)
    draw.ellipse((640, 540, 690, 590), (232, 190, 96))
    draw.rounded_rectangle((410, 270, 590, 420), 16, (232, 190, 96))
    text(draw, (500, 345), "12", 120, (70, 30, 24), "Supplemental/Bodoni 72.ttc", 2, "mm")
    text(draw, (500, 80), "HOTEL AURORA", 72, (246, 216, 160), "Supplemental/Bodoni 72.ttc", 0, "mm")
    return image


def black_coffee_sketches():
    image = Image.new("RGB", (SIZE, SIZE), (238, 226, 204))
    draw = ImageDraw.Draw(image)
    draw.rectangle((0, 0, 330, SIZE), (30, 84, 130))
    draw.ellipse((210, 320, 830, 940), (250, 246, 236), (26, 24, 26), 10)
    draw.ellipse((660, 560, 800, 700), outline=(26, 24, 26), width=26)
    draw.ellipse((310, 420, 730, 840), (26, 24, 26))
    draw.ellipse((336, 446, 704, 814), (72, 40, 24))
    draw.arc((390, 500, 650, 760), 200, 290, (150, 96, 62), 12)
    text(draw, (316, 60), "black", 110, (238, 226, 204), "HelveticaNeue.ttc", 1, "ra")
    text(draw, (346, 60), "coffee", 110, (26, 24, 26), "HelveticaNeue.ttc", 1)
    text(draw, (350, 188), "Theo Lindqvist Trio", 48, (30, 84, 130), "HelveticaNeue.ttc", 0)
    return image


def polar_postcards():
    image = gradient((8, 16, 46), (20, 64, 92))
    for i, color in enumerate([(70, 240, 170), (110, 250, 210), (120, 130, 250)]):
        layer = Image.new("L", (SIZE, SIZE))
        draw = ImageDraw.Draw(layer)
        for x in range(0, SIZE, 6):
            y = 330 + i * 60 + math.sin(x / 150 + i) * 90 + math.sin(x / 47) * 18
            draw.line((x, y - 250 + i * 30, x, y), 120, 6)
        image.paste(color, mask=layer.filter(ImageFilter.GaussianBlur(26)))
    draw = ImageDraw.Draw(image)
    draw.polygon([(0, 800), (200, 690), (430, 800), (640, 660), (860, 790), (SIZE, 720), (SIZE, SIZE), (0, SIZE)], (232, 242, 250))
    draw.line((660, 700, 660, 420), (24, 30, 50), 8)
    for i in range(4):
        width = 24 + i * 18
        draw.line((660 - width, 450 + i * 56, 660 + width, 450 + i * 56), (24, 30, 50), 6)
    draw.ellipse((650, 402, 670, 422), (255, 80, 80))
    text(draw, (70, 860), "NORDLICHT RADIO", 60, (20, 44, 80), "Supplemental/Futura.ttc", 0, spacing=6)
    text(draw, (70, 926), "Polar Postcards", 38, (60, 96, 140), "Supplemental/Futura.ttc", 0)
    return image


@lru_cache
def large(title):
    return globals()[title.lower().replace(" ", "_")]()


@lru_cache
def jpeg(title, pixels):
    file = io.BytesIO()
    large(title).resize((pixels, pixels), Image.LANCZOS).save(file, "JPEG", quality=88)
    return file.getvalue()


if __name__ == "__main__":  # one picture with all covers, to look at them
    import sys
    from music import ALBUMS
    sheet = Image.new("RGB", (4 * 330, 3 * 330), "white")
    for i, album in enumerate(ALBUMS):
        sheet.paste(large(album.title).resize((320, 320), Image.LANCZOS), (i % 4 * 330 + 5, i // 4 * 330 + 5))
    sheet.save(sys.argv[1])
