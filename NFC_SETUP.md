# 🔖 Návod na nastavení NFC tagů pro přihlášení řidičů

## 📱 Co potřebujete

1. **NFC tag** (např. NTAG213, NTAG215, NTAG216, Mifare Classic)
2. **Aplikace pro zápis NFC tagů** na Android:
   - **NFC Tools** (doporučeno) - [Google Play](https://play.google.com/store/apps/details?id=com.wakdev.wdnfc)
   - **NFC TagWriter by NXP**
   - **Trigger**

## ✍️ Jak naprogramovat NFC tag

### Možnost 1: Použití NFC Tools (doporučeno)

1. **Stáhněte a nainstalujte** aplikaci **NFC Tools** z Google Play
2. **Otevřete aplikaci** a přejděte na záložku **"WRITE"** (Zápis)
3. **Klikněte na "Add a record"** (Přidat záznam)
4. **Vyberte "Text"** ze seznamu typů záznamů
5. **Zadejte ID řidiče**:
   - Pro Jana Nováka: `D1234`
   - Pro Petra Dvořáka: `D5678`
   - Pro Marii Černou: `D9012`
6. **Přiložte NFC tag** k telefonu
7. **Počkejte na potvrzení** "Write complete!"

### Možnost 2: Použití NFC TagWriter

1. Otevřete aplikaci **NFC TagWriter**
2. Zvolte **"Write tags"**
3. Vyberte **"New dataset"**
4. Přidejte **"Text record"**
5. Napište ID řidiče (např. `D1234`)
6. Klikněte **"Write"**
7. Přiložte NFC tag

## 👥 Dostupní řidiči v systému

| ID Řidiče | Jméno | Depo | Typ vozidla |
|-----------|-------|------|-------------|
| `D1234` | Jan Novák | Depot Slovany | Trolejbus |
| `D5678` | Petr Dvořák | Depot Bory | Autobus |
| `D9012` | Marie Černá | Depot Slovany | Tramvaj |

## 🔧 Přidání nového řidiče

Pokud chcete přidat nového řidiče:

1. Otevřete soubor `assets/drivers.json`
2. Přidejte nový záznam:
```json
{
  "id": "DXXXX",
  "name": "Vaše Jméno",
  "depot": "Depot Název",
  "vehicleType": "bus"
}
```
3. Uložte soubor
4. Znovu spusťte aplikaci
5. Naprogramujte NFC tag s ID `DXXXX`

## 📋 Formát dat na NFC tagu

Aplikace očekává **prostý text (Plain Text)** v NDEF formátu:
- **Typ**: Text Record (NDEF)
- **Obsah**: ID řidiče (např. `D1234`)
- **Kódování**: UTF-8

### Příklad NDEF zprávy:
```
NDEF Message:
  - Record 1: Text Record
    - Text: "D1234"
    - Language: "en"
```

## 🎯 Jak to funguje

1. **Aplikace automaticky čeká** na NFC tag při přihlašovací obrazovce
2. **Přiložte NFC tag** k telefonu (není třeba nic klikat!)
3. **Aplikace načte** ID řidiče z tagu
4. **Automaticky přihlásí** řidiče do systému
5. **Přesměruje** na domovskou obrazovku

## ⚠️ Řešení problémů

### NFC tag se nečte
- Zkontrolujte, že je NFC zapnuto v nastavení telefonu
- Vyzkoušejte jinou pozici tagu na telefonu (antenna bývá různě umístěná)
- Ověřte, že tag obsahuje správný formát dat (Text Record)

### "Neznámý NFC čip" chyba
- Zkontrolujte, že ID řidiče na tagu existuje v `assets/drivers.json`
- Ověřte, že ID je **přesně** ve formátu `DXXXX` (např. `D1234`)
- Zkontrolujte, že na tagu není extra mezery nebo speciální znaky

### NFC není dostupné
- Ujistěte se, že váš telefon podporuje NFC
- Zapněte NFC v Nastavení → Připojení → NFC
- Restartujte aplikaci

## 🔄 Testování bez NFC tagu

Pro testování můžete použit tlačítko **"Simulovat NFC (Demo)"**, které přihlásí Jana Nováka (D1234) bez potřeby NFC tagu.

## 📱 Kompatibilita

- ✅ **Android**: Plná podpora NFC (Android 4.4+)
- ❌ **iOS**: NFC čtení je omezené (pouze iOS 13+ s Core NFC)
- ❌ **Web/Desktop**: NFC není podporováno

---

**Tip:** Pro produkční použití doporučuji zakoupit balení prázdných NFC tagů (NTAG213 nebo NTAG215) a naprogramovat je pro všechny řidiče předem.
