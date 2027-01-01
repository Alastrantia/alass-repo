#include "Linear.h"
#include <string.h>

// A module is the thinnest line of a barcode. All other lines have the width of some modules.
typedef struct {
    bool dark[LinearWidth];
    int count;
    bool isTooWide;
} Modules;

static void AddLine(Modules *modules, int width, bool isDark) {
    for (int i = 0; i < width; i++) {
        if (modules->count == LinearWidth) {
            modules->isTooWide = true;
            return;
        }
        modules->dark[modules->count++] = isDark;
    }
}

// Each digit of `widths` is the width of a line. The first line is dark, the second one is light.
static void AddWidths(Modules *modules, const char *widths, bool startsDark) {
    for (int i = 0; widths[i]; i++)
        AddLine(modules, widths[i] - '0', startsDark ^ (i & 1));
}

// In `pattern`, 1 is a wide line and 0 is a narrow line.
static void AddNarrowAndWide(Modules *modules, const char *pattern, int wide) {
    for (int i = 0; pattern[i]; i++)
        AddLine(modules, pattern[i] == '1' ? wide : 1, !(i & 1));
}

static bool IsDigit(unsigned char character) { return character >= '0' && character <= '9'; }

static bool AreDigits(const unsigned char *text, size_t length) {
    for (size_t i = 0; i < length; i++)
        if (!IsDigit(text[i])) return false;
    return length > 0;
}

// ---- Code 128 ----

static const char *const Code128Widths[] = {
    "212222",  "222122", "222221", "121223", "121322", "131222", "122213", "122312", "132212",
    "221213",  "221312", "231212", "112232", "122132", "122231", "113222", "123122", "123221",
    "223211",  "221132", "221231", "213212", "223112", "312131", "311222", "321122", "321221",
    "312212",  "322112", "322211", "212123", "212321", "232121", "111323", "131123", "131321",
    "112313",  "132113", "132311", "211313", "231113", "231311", "112133", "112331", "132131",
    "113123",  "113321", "133121", "313121", "211331", "231131", "213113", "213311", "213131",
    "311123",  "311321", "331121", "312113", "312311", "332111", "314111", "221411", "431111",
    "111224",  "111422", "121124", "121421", "141122", "141221", "112214", "112412", "122114",
    "122411",  "142112", "142211", "241211", "221114", "413111", "241112", "134111", "111242",
    "121142",  "121241", "114212", "124112", "124211", "411212", "421112", "421211", "212141",
    "214121",  "412121", "111143", "111341", "131141", "114113", "114311", "411113", "411311",
    "113141",  "114131", "311141", "411131", "211412", "211214", "211232", "2331112",
};

// The three sets of Code 128: A has control characters, B has small letters, C has pairs of digits.
enum { ChangeToC = 99, ChangeToB = 100, ChangeToA = 101, StartA = 103, StartB, StartC, Stop };

typedef struct {
    Modules *modules;
    int set; // 'A', 'B', 'C', or 0 before the first character
    int sum;
    int position;
} Code128;

static void AddCode128Value(Code128 *code, int value) {
    AddWidths(code->modules, Code128Widths[value], true);
    code->sum += value * (code->position ? code->position : 1);
    code->position++;
}

static void UseSet(Code128 *code, int set) {
    if (code->set == set) return;
    int start = set == 'A' ? StartA : set == 'B' ? StartB : StartC;
    int change = set == 'A' ? ChangeToA : set == 'B' ? ChangeToB : ChangeToC;
    AddCode128Value(code, code->set ? change : start);
    code->set = set;
}

static size_t CountDigits(const unsigned char *text, size_t length) {
    size_t count = 0;
    while (count < length && IsDigit(text[count]))
        count++;
    return count;
}

static bool AddCode128(Modules *modules, const unsigned char *text, size_t length) {
    Code128 code = {.modules = modules};
    size_t i = 0;
    while (i < length) {
        size_t digits = CountDigits(text + i, length - i);
        // Set C is shorter for a long number. It needs an even quantity of digits.
        bool isLong = digits >= 4 || (digits == length && digits == 2);
        if (isLong && digits % 2 == 0) {
            UseSet(&code, 'C');
            for (; digits; digits -= 2, i += 2)
                AddCode128Value(&code, (text[i] - '0') * 10 + text[i + 1] - '0');
            continue;
        }
        unsigned char character = text[i++];
        if (character > 127) return false;
        if (character < 32) UseSet(&code, 'A');
        else if (character > 95 || code.set != 'A') UseSet(&code, 'B');
        AddCode128Value(&code, character < 32 ? character + 64 : character - 32);
    }
    AddWidths(modules, Code128Widths[code.sum % 103], true);
    AddWidths(modules, Code128Widths[Stop], true);
    return true;
}

// ---- Code 39 ----

static const char Code39Characters[] = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%*";
static const char *const Code39Patterns[] = {
    "000110100", "100100001", "001100001", "101100000", "000110001", "100110000", "001110000",
    "000100101", "100100100", "001100100", "100001001", "001001001", "101001000", "000011001",
    "100011000", "001011000", "000001101", "100001100", "001001100", "000011100", "100000011",
    "001000011", "101000010", "000010011", "100010010", "001010010", "000000111", "100000110",
    "001000110", "000010110", "110000001", "011000001", "111000000", "010010001", "110010000",
    "011010000", "010000101", "110000100", "011000100", "010101000", "010100010", "010001010",
    "000101010", "010010100",
};

static bool AddCode39Character(Modules *modules, unsigned char character, int wide) {
    const char *found = character ? strchr(Code39Characters, character) : NULL;
    if (!found) return false;
    AddNarrowAndWide(modules, Code39Patterns[found - Code39Characters], wide);
    AddLine(modules, 1, false);
    return true;
}

static bool AddCode39(Modules *modules, const unsigned char *text, size_t length, int wide) {
    // The character * is the start and the end. Some messages contain it already.
    if (length >= 2 && text[0] == '*' && text[length - 1] == '*') {
        text++;
        length -= 2;
    }
    AddCode39Character(modules, '*', wide);
    for (size_t i = 0; i < length; i++)
        if (text[i] == '*' || !AddCode39Character(modules, text[i], wide)) return false;
    AddCode39Character(modules, '*', wide);
    modules->count--; // the light line after the last character
    return length > 0;
}

// ---- EAN 13 ----

static const char *const EANWidths[] = {"3211", "2221", "2122", "1411", "1132",
                                        "1231", "1114", "1312", "1213", "3112"};
// The first digit has no lines. It selects which of the next six digits are in reverse.
static const char *const EANReversed[] = {"000000", "001011", "001101", "001110", "010011",
                                          "011001", "011100", "010101", "010110", "011010"};

static int EANCheckDigit(const unsigned char *digits) {
    int sum = 0;
    for (int i = 0; i < 12; i++)
        sum += (digits[i] - '0') * (i % 2 ? 3 : 1);
    return (10 - sum % 10) % 10;
}

static bool AddEAN13(Modules *modules, const unsigned char *text, size_t length) {
    if (!AreDigits(text, length) || (length != 12 && length != 13)) return false;
    int check = EANCheckDigit(text);
    if (length == 13 && text[12] - '0' != check) return false;
    const char *reversed = EANReversed[text[0] - '0'];
    AddWidths(modules, "111", true);
    for (int i = 1; i <= 6; i++) {
        const char *widths = EANWidths[text[i] - '0'];
        for (int k = 0; k < 4; k++)
            AddLine(modules, widths[reversed[i - 1] == '1' ? 3 - k : k] - '0', k & 1);
    }
    AddWidths(modules, "11111", false);
    for (int i = 7; i <= 12; i++)
        AddWidths(modules, EANWidths[i == 12 ? check : text[i] - '0'], true);
    AddWidths(modules, "111", true);
    return true;
}

// ---- Interleaved 2 of 5 ----

static const char *const ITFPatterns[] = {"00110", "10001", "01001", "11000", "00101",
                                          "10100", "01100", "00011", "10010", "01010"};

static bool AddITF(Modules *modules, const unsigned char *text, size_t length, int wide) {
    if (!AreDigits(text, length)) return false;
    AddWidths(modules, "1111", true);
    bool hasOddLength = length % 2; // then the first digit becomes a 0
    for (size_t i = 0; i < length + hasOddLength; i += 2) {
        int first = hasOddLength ? (i ? text[i - 1] - '0' : 0) : text[i] - '0';
        int second = text[i + 1 - hasOddLength] - '0';
        for (int k = 0; k < 5; k++) {
            AddLine(modules, ITFPatterns[first][k] == '1' ? wide : 1, true);
            AddLine(modules, ITFPatterns[second][k] == '1' ? wide : 1, false);
        }
    }
    AddNarrowAndWide(modules, "100", wide);
    return true;
}

// ---- Codabar ----

static const char CodabarCharacters[] = "0123456789-$:/.+ABCD";
static const char *const CodabarPatterns[] = {
    "0000011", "0000110", "0001001", "1100000", "0010010", "1000010", "0100001",
    "0100100", "0110000", "1001000", "0001100", "0011000", "1000101", "1010001",
    "1010100", "0010101", "0011010", "0101001", "0001011", "0001110",
};

static bool AddCodabarCharacter(Modules *modules, unsigned char character, int wide) {
    const char *found = character ? strchr(CodabarCharacters, character) : NULL;
    if (!found) return false;
    AddNarrowAndWide(modules, CodabarPatterns[found - CodabarCharacters], wide);
    AddLine(modules, 1, false);
    return true;
}

static unsigned char Uppercase(unsigned char character) {
    return character >= 'a' && character <= 'z' ? character - 32 : character;
}

static bool IsCodabarEnd(unsigned char character) {
    return Uppercase(character) >= 'A' && Uppercase(character) <= 'D';
}

static bool AddCodabar(Modules *modules, const unsigned char *text, size_t length, int wide) {
    // A letter from A to D is the start and the end. Use A if the message does not have them.
    bool hasEnds = length >= 2 && IsCodabarEnd(text[0]) && IsCodabarEnd(text[length - 1]);
    if (!hasEnds) AddCodabarCharacter(modules, 'A', wide);
    for (size_t i = 0; i < length; i++) {
        bool isEnd = hasEnds && (i == 0 || i == length - 1);
        if (IsCodabarEnd(text[i]) != isEnd) return false;
        if (!AddCodabarCharacter(modules, Uppercase(text[i]), wide)) return false;
    }
    if (!hasEnds) AddCodabarCharacter(modules, 'A', wide);
    modules->count--; // the light line after the last character
    return length > 0;
}

// ---- pixels ----

static bool AddCode(Modules *modules, LinearFormat format, const unsigned char *text,
                    size_t length, int wide) {
    switch (format) {
    case LinearCode128: return AddCode128(modules, text, length);
    case LinearCode39: return AddCode39(modules, text, length, wide);
    case LinearEAN13: return AddEAN13(modules, text, length);
    case LinearITF: return AddITF(modules, text, length, wide);
    case LinearCodabar: return AddCodabar(modules, text, length, wide);
    case LinearNone: return false;
    }
    return false;
}

// The pixels of one module. A scanner needs 10 light modules on each side of the barcode. The
// white paper of PassKit gives 12 pixels of them.
static int ModuleSize(int modules) {
    int size = 1;
    while (size < 4 && modules * (size + 1) <= LinearWidth - 2 * (10 * (size + 1) - 12))
        size++;
    return size;
}

bool DrawLinearCode(LinearFormat format, const unsigned char *text, size_t length,
                    unsigned char row[LinearWidth]) {
    if (!length) return false;
    Modules modules = {.count = 0};
    int size = 0;
    // Wide lines with 3 modules are easier to scan. With 2 modules, more characters are possible.
    for (int wide = 3; wide >= 2 && size < 2; wide--) {
        modules = (Modules){.count = 0};
        if (!AddCode(&modules, format, text, length, wide)) return false;
        size = modules.isTooWide ? 0 : ModuleSize(modules.count);
    }
    if (!size) return false;
    memset(row, 255, LinearWidth);
    int left = (LinearWidth - modules.count * size) / 2;
    for (int i = 0; i < modules.count; i++)
        if (modules.dark[i]) memset(row + left + i * size, 0, size);
    return true;
}
