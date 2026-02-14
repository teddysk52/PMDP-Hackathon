# Nastavení serveru pro rychlé automatické nalezení

## Rychlé hledání serveru

Aplikace PMDP-Hackathon nyní používá optimalizované hledání serveru, které testuje pouze tyto IP adresy:

1. **Hotspot IP adresy:**
   - `192.168.43.1` (Android hotspot)
   - `172.20.10.1` (iOS hotspot)

2. **Pevné IP v aktuální podsíti (.1 až .5):**
   - `X.X.X.1`
   - `X.X.X.2`
   - `X.X.X.3`
   - `X.X.X.4`
   - `X.X.X.5`

kde `X.X.X` je podsíť klienta (např. pokud je klient na `172.19.146.246`, zkouší `172.19.146.1-.5`)

**Výhoda:** Hledání trvá jen několik sekund místo minuty!

## Jak nastavit server

### Varianta 1: Hotspot (nejjednodušší)
Pokud používáte zařízení jako hotspot, server automaticky běží na `.1` (gateway adrese).

**Android hotspot:**
1. Zapněte mobilní hotspot na zařízení se serverem
2. Server automaticky dostane IP `192.168.43.1`
3. Klient se připojí na stejný hotspot
4. Automatické nalezení funguje okamžitě!

**iOS hotspot:**
1. Zapněte osobní hotspot na iPhone/iPad se serverem
2. Server automaticky dostane IP `172.20.10.1`
3. Klient se připojí na stejný hotspot
4. Automatické nalezení funguje okamžitě!

### Varianta 2: Statická IP na WiFi
Pokud oba devices jsou na stejné WiFi síti:

**Na zařízení se serverem:**
1. Otevřete Nastavení → WiFi
2. Klikněte na připojenou síť → Upravit síť
3. Pokročilé možnosti → DHCP → Statická IP
4. Nastavte IP adresu na jednu z: `.1`, `.2`, `.3`, `.4`, nebo `.5`
   - Příklad: Pokud je router na `192.168.1.1`, nastavte server na `192.168.1.2`
   - Příklad: Pokud máte podsíť `172.19.146.x`, nastavte server na `172.19.146.1`
5. Uložte a restartujte PMDP server aplikaci

### Varianta 3: DHCP rezervace na routeru
Pokud máte přístup k nastavení routeru:

1. Přihlaste se do administrace routeru
2. Najděte DHCP nastavení nebo "Address Reservation"
3. Přidejte rezervaci pro MAC adresu server zařízení
4. Nastavte rezervovanou IP na jednu z `.1-.5` (nejlépe `.2` pokud `.1` je router)
5. Restartujte server zařízení

### Varianta 4: Ruční zadání IP (fallback)
Pokud nemůžete změnit IP serveru:

1. Spusťte PMDP server a zjistěte jeho IP adresu
2. V PMDP-Hackathon klikněte na "Nastavení připojení"
3. Zadejte IP adresu serveru ručně
4. Klikněte "Test připojení"
5. Pokud funguje, klikněte "Uložit a spustit"

## Poznámky

- **Doporučená varianta:** Hotspot (varianta 1) - nejrychlejší a nejspolehlivější
- **Časová úspora:** Quick scan ~5-10 sekund vs. full scan ~60 sekund
- **Plné hledání:** Pokud quick scan selže, můžete použít tlačítko "Hledat v celé síti"
- Server musí běžet na portu **8080** (výchozí)
- Oba devices musí být na **stejné síti** (stejná WiFi nebo hotspot)
