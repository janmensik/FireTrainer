# Metodické a herní zadání výcvikové Roblox aplikace FireTrainer v2 (JPO ČR)

Tento dokument definuje kompletní zadání pro **verzi 2** výcvikového 3D simulátoru **FireTrainer** v Roblox Studio pro **Jednotky požární ochrany (JPO)** České republiky, vycházející z **Bojového řádu jednotek PO (BŘ)** a **Cvičebního řádu** (lokální podklady v [znalostni_baze.md](znalostni_baze.md) a složce [zdroje/](zdroje)).

> [!IMPORTANT]
> **Proč vzniká verze 2 (poučení z v1):**
> První verze selhala kvůli nepropojeným skriptům mimo Rojo (skryté zavaděče v `.rbxlx`, nespouštěný `NozzleController`), nefunkční logice proudění vody (ventil rozdělovače nešel otevřít, hadici C nebylo možné spojit s proudnicí v ruce), křehkému hádání hitboxů na cizích modelech CAS a absenci klíčových prvků (role, scénáře, termokamera, dýchací technika, okluze vody stěnami a přirozené následky chyb). Verze 2 je navržena od základu jako **100% Rojo-first volný taktický sandbox** s realistickou fyzikou, reálnými následky a srozumitelnou zpětnou vazbou podle BŘ.

---

## 1. Základní vize a filozofie simulátoru

* **Platforma:** Roblox Studio (Luau, 100% spravováno přes Rojo ze složky `src/`).
* **Počet hráčů:** Flexibilně **1 až 6 hráčů** (od sólového výcviku/testování až po plné **Družstvo 1+5**).
* **Herní filozofie:** **Volný taktický sandbox (Free Sandbox)** bez umělých kolejnic, bez zamykání postupu a bez nucených tabletových/KOPIS dialogů.
  * Hra automaticky rozpoznává stav zásahu čistě z **fyzických akcí hráčů v prostoru**.
  * Taktické a bezpečnostní chyby nejsou trestány umělým „Game Over“, ale **reálnými fyzikálními následky** v prostředí (popálení, výšleh plamene, zpětný ráz, udušení v kouři, prasknutí hadice, poškození CAS teplem, opětovné vzplanutí) doplněnými o **instruktorské upozornění (Toast)** s odkazem na konkrétní metodický list Bojového řádu.
* **Jazyk:** 100% čeština v dokumentaci, komentářích i herním rozhraní.

---

## 2. Dynamický systém rolí (Družstvo 1+5)

Každý hráč si při vstupu do mise (nebo kdykoli na nástupním místě u CAS) zvolí svou výchozí pozici v družstvu **1+5**:

| Role | Zkratka | Primární zaměření v plném obsazení |
| :--- | :--- | :--- |
| **Velitel zásahu** | `VZ` | Průzkum, řízení zóny a taktiky, práce s termokamerou (TIC), kontrola skrytých ohnisek a teploty konstrukcí. |
| **Strojník** | `S` | Taktické ustavení CAS, zajištění klíny a majáky, obsluha čerpadla (PTO, sání, výtlaky, RPM/tlak), doplňování vody z hydrantu. |
| **Hasič 1** | `H1` | První útočná dvojice – rozvinutí proudu C1, ovládání kombinované proudnice, hašení a chlazení. |
| **Hasič 2** | `H2` | Pomocník útočné dvojice – pokládka rozdělovače, vedení B, obsluha ventilů rozdělovače, fyzické jištění H1 proti zpětnému rázu, uzavírání ventilů (LPG) / otevírání prostor. |
| **Hasič 3** | `H3` | Druhá dvojice / podpora – zajištění místa zásahu (kužely, páska), napojení hydrantu na CAS nebo tvorba 2. útočného/ochranného proudu C2. |
| **Hasič 4** | `H4` | Druhá dvojice / podpora – násilný vstup (Halligan/páčidlo), obsluha přetlakového ventilátoru (PPV), záloha a vyhledávání osob. |

### Pravidlo dynamického přebírání povinností (Solo až 1+5)
* Role, kterou **obsadil živý hráč**, dává tomuto hráči přednostní kontrolu (např. při 6 hráčích má čerpadlo primárně Strojník).
* Povinnosti **neobsazených rolí se automaticky odemykají** všem přítomným hráčům. Jeden hráč (1+0) tak dokáže plynule ustavit CAS, natáhnout vedení, pustit čerpadlo, vzít proudnici, měřit termokamerou i ovládat PPV ventilátor.
* Hráč si může navíc u CAS nebo přes rychlé menu roli kdykoli přepnout, pokud je cílová role volná.

---

## 3. Scénáře v2

Scénáře se spouštějí ze společného lobby / nabídky scénáře. Každý scénář generuje větrné podmínky (směr a rychlost větru ovlivňující šíření kouře, sálání a účinnost PPV) a prostředí silnice či zástavby.

### Scénář A: Požár osobního automobilu (3 varianty pohonu)
Vozidlo stojí na pozemní komunikaci s projíždějícím AI provozem (dokud není provoz usměrněn/zastaven). Hráči mohou zvolit nebo náhodně dostat jednu ze tří variant pohonu:

1. **Spalovací motor – benzín/nafta (`ICE`)**
   * Ohniska: motorový prostor (krytý kapotou), kola/pneumatiky, interiér kabiny, případně unikající kapalné palivo na vozovce pod nádrží.
   * Specifika:
     * Zavřená kapota blokuje přímý zásah kompaktním proudem do motoru – je nutné kapotu vypáčit/otevřít ručním nářadím (Halligan/páčidlo) z bezpečného úhlu (ne přímo před čumákem kvůli riziku vystřelení plynových vzpěr/tlumičů nárazníku).
     * Kapalné palivo při teplotě nad 250 °C reaguje na přímý kompaktní proud **vzkypěním a výšlehem páry/plamene** (`ML N.5`, `ML P.2`); správný postup je roztříštěný/mlhový proud nebo chlazení z bezpečné vzdálenosti.

2. **Pohon na plyn (`CNG` / `LPG`) – `ML D.5`**
   * Ohniska + prvky: navíc tlaková nádrž (v kufru u LPG / pod podlahou u CNG), multiventil a pojistný ventil.
   * Specifika:
     * Vozidlo nese (nebo má požárem poškozenou) identifikaci LPG/CNG – nutné odhalit průzkumem.
     * Přehřátí tlakové nádoby nad kritickou mez (90–110 °C u pojistky / déletrvající sálání bez chlazení) způsobí otevření pojistného ventilu s **dlouhým směrovým výšlehem plamene** (`ML D.5`). Pokud se nádrž nechladí a plamen dále eskaluje, hrozí destrukce nádrže (BLEVE / fyzikální výbuch dle `ML N.16`).
     * **Správný postup:** Chladit tlakovou nádrž, přistoupit pod ochranou vodní clony (120°) nebo druhého krycího proudu k uzavření multiventilu, a pokud unikající plyn již hoří, **nechat ho kontrolovaně vyhořet za současného chlazení okolí a nádrže** (nikdy nesfouknout samotný plamen bez zastavení úniku, jinak vznikne výbušný oblak!).

3. **Elektrické vozidlo (`EV`) – `ML D.7`**
   * Ohniska + prvky: vysokonapěťová trakční baterie v podvozku (400–800 V), volitelně nabíjecí kabel připojený k wallboxu/sloupku, servisní odpojovač HV (Service Plug / záchranářská smyčka).
   * Specifika:
     * Pokud je EV připojeno k nabíjecí stanici, není galvanicky odděleno od veřejné sítě – hašení vodou před odpojením nabíjení způsobí **riziko úrazu elektrickým proudem** (`ML D.7`, `ML N.14`).
     * Hasiči musí provést deaktivaci HV (tlačítko v kabině / servisní odpojovač pod kapotou či v kufru).
     * Baterie má vysokou tepelnou setrvačnost a sklon k **tepelnému úniku (thermal runaway)** – i po zdánlivém uhašení povrchového požáru se baterie může znovu rozhořet, pokud není její teplota na termokameře sražena pod bezpečnou mez (< 60 °C) dlouhodobým chlazením podvozku.

### Scénář B: Požár v uzavřeném prostoru – Garáž (`ML P.14`, `ML P.9`, `ML N.5`)
Samostatná nebo řadová zděná garáž s hlavními výklopnými/dvoukřídlými vraty, zadním oknem/vedlejším průchodem (možný odváděcí otvor), zaparkovaným vozidlem, hořlavinami/pneumatikami a tlakovou lahví uvnitř. Volitelně figurína ohrožené osoby uvnitř.

* **Specifika uzavřeného prostoru:**
  1. **Tepelná vrstva a zakouření:** V horní části garáže se akumuluje horký toxický kouř (`SmokeDensity` + `CeilingGasTemp`). Bez nasazené dýchací techniky (`IDP/SCBA`) uvnitř hráč rychle ztrácí vědomí/zdraví (`ML N.3`, `ML N.13`).
  2. **Kontrola dveří/vrat před vstupem:** Hráč by měl zkontrolovat teplotu vrat termokamerou (nebo pohmatem) a při otevírání stát **mimo prostor před vraty** (`ML P.14`). Prudké otevření vrat bez chlazení a přítomnosti zavodněného proudu při vysoké teplotě plynů může vyvolat **backdraft / prudký výšleh plamenů**.
  3. **Ochlazování kouřové vrstvy (krátké mlhové vstřiky):** Stříkání dlouhým kompaktním proudem do stropu nebo nadměrné lití mlhy zvenčí naruší tepelnou rovnováhu a přinese **opaření horkou parou** (`ML N.5`). Efektivní je krátké pulzování mlhovým proudem do horní vrstvy a postupný vstup u podlahy.
  4. **Přetlaková ventilace (PPV) – `ML P.9`:**
     * Hráč vybere přetlakový ventilátor z CAS, postaví jej před přiváděcí otvor (vrata) tak, aby kužel pokryl vstup, a spustí ho.
     * **Klíčové pravidlo `ML P.9`:** Nejprve musí být připraven zavodněný proud a **vytvořen odváděcí otvor** (otevřeno/vylomeno zadní okno nebo dveře). Spuštění PPV bez odváděcího otvoru nebo hašení zvenčí proti odváděcímu otvoru zatlačí kouř a plameny zpět na hasiče!

### Scénář C: Požár rodinného domu (`ML O.6`, `ML P.12`, `ML P.2`, `ML N.14`)
Dvoupodlažní dům u silnice. V přízemí hoří kuchyň s unikajícím plynem a obývák, v patře dětský pokoj. V ložnici v patře leží osoba.

* **Kroky zásahu (v libovolném pořadí, chyby mají následky):**
  1. **Žebřík:** ustavit k oknu v patře mimo plameny z okna pod ním, kolega jistí patku. Žebřík s hasičem nelze odnést.
  2. **Vypnutí energií:** hlavní vypínač na pravé straně domu, hlavní uzávěr plynu (HUP) na levé straně. Hašení vodou při zapnuté elektřině zraňuje, sražení plamene při otevřeném HUP vede k výbuchu nahromaděného plynu.
  3. **Obhlídka okolí:** obejít dům ze všech čtyř stran ještě před vstupem.
  4. **Vstup:** vypáčit dveře Halliganem, vstupovat s maskou IDP a nejméně ve dvou.
  5. **Hašení:** všechna čtyři ohniska v obou podlažích.
* Navíc: záchrana osoby z patra a odvětrání domu ventilátorem PPV.

### Úvodní menu
Po připojení se otevře společné menu. Hráči si v něm sestaví družstvo 1+5, velitel zásahu vybere scénář a zahájí zásah pro všechny. Dokud funkce velitele není obsazená, může vybírat a zahájit kdokoli. Kdo si funkci nevybere, dostane při zahájení první volnou.

---

## 4. Detailní popis všech herních systémů

### 4.1 Taktické ustavení CAS (bez jízdní fyziky)
* Po spuštění scénáře se Strojník (nebo první hráč) nachází v režimu **Taktického umístění CAS** (náhled průsvitné siluety Tatry/CAS na mapě s vyznačeným směrem větru a měřičem vzdálenosti k objektu požáru).
* Hráč vybere polohu a natočení CAS (např. před ohniskem jako krytí proti provozu, s odstupem **min. 10 m** pro běžný požár / **min. 15–30 m** při riziku výbuchu/LPG, ideálně na **návětrné straně**).
* Jakmile CAS stojí, Strojník musí u vozidla provést základní zajištění (`ML O.5`):
  * **Zakládací klíny / parkovací brzda** (bez zajištění nelze aktivovat PTO nebo vozidlo popojede).
  * **Výstražná světla a oranžová alej** (snižují riziko kolize AI provozu s technikou).
* *Následky chyb:* Ustavení blíže než 10 m nebo po větru způsobí zaplavování okolí čerpadla kouřem a postupné přehřívání/poškození CAS + instruktorské upozornění dle `ML O.5`.

### 4.2 Ochranné prostředky (OOP) a dýchací technika (IDP / SCBA)
* Všichni zasahující si u CAS (nebo volbou výstroje) oblékají **třívrstvý zásahový oblek + přilbu + rukavice** (a případně výstražnou vestu pro řízení provozu dle `ML O.14`).
* Pro vstup do zakouřeného prostředí (garáž nebo hustý kouř u vozidla po větru) je nutné nasadit **izolační dýchací přístroj (IDP / SCBA)**:
  * Zásoba vzduchu (např. **300 bar / 1800 litrů**, zobrazováno na manometru v HUD).
  * Spotřeba vzduchu roste s fyzickou námahou (běh, práce s nářadím).
  * Při poklesu pod 55 bar se spustí **akustický varovný signál (píšťalka)**.
  * Zásah bez IDP v kouři způsobuje zhoršení vidění (kašel, tmavnutí obrazu) a rychlý úbytek zdraví (`ML N.3`, `ML N.13`).

### 4.3 Zajištění místa zásahu a silniční provoz (`ML O.14`)
* Po vozovce projíždí v pravidelných intervalech AI civilní vozidla.
* Hasiči mohou z CAS vyjmout **výstražné kužely** a **vytyčovací pásku** a rozestavit je na vozovku před/za CAS.
* Kužely vytvoří dynamickou zónu zpomalení/zastavení nebo odklonu AI dopravy. Bez kuželů (a bez zapnuté výstražné aleje na CAS) hrozí nebezpečné míjení či srážka AI vozidla s hasiči v jízdním pruhu (`ML N.10`, `ML O.14`).

### 4.4 Roletové skříně CAS a vybavení
Všichni hráči mají přístup k jasně označeným roletám CAS (ProximityPrompt s přehledným názvem a ikonou):
* **Pravá/Levá roleta – Hadice a armatury:** Hadice B75, Hadice C52, Rozdělovač, Kombinovaná proudnice C52, Hydrantový nástavec / klíč.
* **Zadní prostor – Čerpadlo:** Interaktivní panel čerpadla CAS.
* **Technická roleta:** Termokamera (TIC), Přetlakový ventilátor (PPV), Výstražné kužely, Vytyčovací páska, Zakládací klíny, Ruční nářadí (Halligan / páčidlo), Izolační dýchací přístroj (IDP).

### 4.5 Systém pokládání a spojování hadic (Walk-and-Lay) + Vodní síť
Aby nedošlo k chybám v1, je celý hadicový řetězec řešen **konektory ve světě (Sockety s `ProximityPrompt`)** a **fyzicky stabilním vykreslením pomocí lomených `Beam` segmentů kopírujících terén**:

1. **Pokládka rozdělovače:** Hráč vezme Rozdělovač, na zemi vidí průsvitný náhled a kliknutím ho položí na zem. Rozdělovač má 1× vtok B a 3× výtok (levý C, střední B, pravý C), každý s vlastním **samostatným otočným ventilem** ovladatelným přes `ProximityPrompt`!
2. **Tahání hadice (Walk-and-Lay):**
   * Hráč s nástrojem `Hadice B` nebo `Hadice C` přijde k volnému výtoku (např. `Výtlak CAS` nebo `Výtok rozdělovače`), stiskne `E` (**Připojit začátek hadice**).
   * Hadice se za hráčem vizuálně odvíjí v reálném čase, jak hráč kráčí směrem k cíli (až do max. reálné délky, např. 20 m pro jednu hadici; v případě potřeby lze napojit další díl nebo položit spojku).
   * Po příchodu k cílovému portu (vtok rozdělovače / plnicí hrdlo CAS z hydrantu) hráč stiskne `E` (**Zapojit konec hadice**).
   * **Klíčové vylepšení proti v1 (Proudnice C):** Hráč může konec natažené hadice C položit na zem jako **volnou koncovku C** (vytvoří se na zemi konektor `HoseEnd_C`) a k ní si kdykoli následně připnout proudnici (`Připojit proudnici`), NEBO si hráč s proudnicí v ruce dojde k volnému výtoku C na rozdělovači / konci hadice C a stiskne `E` pro okamžité napojení proudnice do své ruky! (Plně funkční v 1 hráči i v 6 hráčích).
3. **Hydrantové zásobování (`ML P.4`):** Z nedalekého podzemního/nadzemního hydrantu lze natáhnout hadici B do sacího/plnicího hrdla CAS a otevřít hydrant – tím se doplňuje 4000 l nádrž CAS.
4. **Vícevětvový graf `WaterNetworkGraph`:**
   * Počítá tlak a průtok pro každou větev současně: `Hydrant -> CAS Nádrž -> Čerpadlo -> Vedení B -> Rozdělovač -> [Větev C1, Větev B-střed, Větev C2]`.
   * Otevření nezaslepeného výtoku bez připojené hadice způsobí **volný výtok vody na zem** s velkým úbytkem zásoby a poklesem tlaku v ostatních větvích.
   * Tlakové ztráty třením rostou se skutečnou délkou natažených hadic a celkovým průtokem obou proudů.

### 4.6 Čerpadlo CAS (`PumpPanel`)
Ovládání u zadní rolety CAS klávesou `F`. Okno má podobu skutečného panelu (vzor THT CAS 30, čerpadlo PKA 3000): kola výtlaků po stranách, tři budíky (sání, výtlak NT, přívod z hydrantu), otočné ovladače, otáčkoměr, LED stav vody a páka plynu.
* **Pořadí:** zajistit vozidlo → hlavní vypínač → pomocný pohon → sání z nádrže → vývěva (zavodnění) → výtlak → tlak 6–8 bar. Bez zavodnění čerpadlo nedá tlak, delší chod nasucho hlásí instruktor.
* **Regulace tlaku:** ruční plyn, nebo předvolba 4 / 6 / 8 bar.
* Vysoký tlak a přimíšení pěnidla hra nesimuluje, proto na panelu nejsou.
* **PTO (Pomocný pohon):** Lze zapnout pouze se zapnutým hlavním vypínačem, při zajištěné parkovací brzdě / klínech a při volnoběhu (do 1000 ot/min).
* **Ventil Sání z nádrže** a **Ventil Plnění z hydrantu**.
* **Ventily Výtlak B1 / B2**.
* **Páka ručního plynu (RPM 800–2800):** Plynulá regulace tlaku na výtlaku (0–16 bar).
* **Optimální pracovní tlak:** **6–8 bar**.
  * `< 4 bar`: slabý dostřel, nedostatečná atomizace mlhy.
  * `> 10 bar`: vysoký zpětný ráz na proudnici; při `> 12 bar` hrozí **poškození / prasknutí hadice** (pokud tlak není snížen) a náhlá ztráta vody v větvi.

### 4.7 Kombinovaná proudnice C52, míření s okluzí a zpětný ráz
* **Ovládání HUD + klávesové zkratky:**
  * `LMB` / tlačítko: Otevřít / zavřít pákový ventil.
  * `Q` / `E` nebo tlačítka: Nastavení průtoku (**50, 100, 150, 200, 250 l/min**).
  * `R` nebo kolečko myši: Plynulé/stupňovité přepínání tvaru proudu:
    1. **Kompaktní proud (0°):** Dosah 18–20 m, maximální průraznost na pevné žhnoucí jádro (`Fuel`), nízké plošné chlazení kouře. Nebezpečné na horké kapalné palivo (>250 °C) a do horkého kouře ve stropě (rozvíří páru).
    2. **Roztříštěný / mlhový proud (45°):** Dosah 8–10 m, nejvyšší chlazení plynů a povrchových ploch (`Heat` + `CeilingGasTemp`), minimální riziko výšlehu kapalných paliv.
    3. **Ochranná vodní clona (120°):** Dosah 3 m, vytváří před hasičem (a těsně vedle něj) tepelný štít blokující 80–90 % sálavého tepla – umožňuje bezpečný přístup k LPG ventilu nebo ústup.
* **Míření a okluze:** Proud vody směřuje přesně ke kurzoru/středu kamery pomocí serverem ověřeného raycastu a objemového kužele. **Zavřená kapota, dveře auta, zeď nebo zavřená vrata garáže proud zastaví** – voda se odrazí od povrchu a neuhasí vnitřní ohnisko, dokud se překážka neotevře!
* **Zpětný ráz a fyzické jištění (H2):**
  * Při průtoku `> 150 l/min` a tlaku `> 8 bar` na proudnici vzniká silný zpětný ráz (tlačí postavu vzad, rozostřuje/rozkymácí míření).
  * Pokud za hasičem stojí spoluhráč a drží interakci **"Jistit proudnici"**, zpětný ráz se plně kompenzuje.
  * Pokud hasič není jištěn (a nejde o solo režim nebo překročí kritický limit tlaku > 10 bar po dobu 3 s), postava na serveru spadne na zem, proudnice se vytrhne a chaoticky stříká kolem sebe, dokud ji nezavře nebo někdo nesníží tlak.

### 4.8 Termokamera (TIC)
* Nástroj dostupný z CAS (`Termokamera`).
* Držením pravého tlačítka myši (ADS) nebo připnutím režimu se aktivuje **reálný FLIR náhled** přes `ViewportFrame` / tepelné mapování všech `ThermalTarget` objektů v zorném poli:
  * `< 40 °C`: tmavě modrá / fialová (bezpečné).
  * `40–120 °C`: azurová až žlutá (zahřátá konstrukce, zahřívající se baterie nebo LPG nádrž).
  * `120–300 °C`: oranžová až červená (skrytá ohniska za kapotou/vratech, horká kouřová vrstva).
  * `> 300 °C`: svítivě bílá (aktivní jádro hoření).
* Uprostřed displeje termokamery je **křížový bodový teploměr** ukazující přesnou teplotu zaměřeného povrchu v `°C` (funguje i přes kouř, takže VZ najde ohniska i hledané osoby v zakouřené garáži!).

---

## 5. Instruktorská upozornění (Toast) dle Bojového řádu

Místo pevného skóre na konci zobrazuje hra při porušení zásady stručný, neblokující **Instruktorský záznam / upozornění** v rohu obrazovky (s odkazem na ML BŘ a vysvětlením probíhajícího fyzikálního následku), např.:

* **[BŘ ML O.5]** *„CAS ustavena příliš blízko (< 10 m) nebo po větru – technika je vystavena kouři a sálavému teplu.“*
* **[BŘ ML O.5]** *„CAS není zajištěna klíny/brzdou ani výstražným osvětlením.“*
* **[BŘ ML O.14 / N.10]** *„Pracujete v neuzavřené komunikaci bez výstražných kuželů – hrozí střet s provozem.“*
* **[BŘ ML N.3 / N.13]** *„Vstup do hustého kouře bez dýchací techniky (IDP) – dochází k intoxikaci a úbytku zdraví.“*
* **[BŘ ML P.2 / N.5]** *„Vzkypění kapalného paliva kompaktním proudem! Použijte roztříštěný proud.“*
* **[BŘ ML D.5]** *„Tlaková nádrž LPG/CNG se přehřívá! Chlaďte nádrž a použijte vodní clonu při uzavírání ventilu.“*
* **[BŘ ML D.7]** *„EV je stále připojeno k nabíjecí stanici – nebezpečí úrazu elektrickým proudem při hašení!“*
* **[BŘ ML D.7]** *„Baterie EV zůstává horká (> 60 °C) – hrozí opětovné vzplanutí (thermal runaway).“*
* **[BŘ ML P.14]** *„Otevírání vrat bez kontroly teploty / stání v ose vrat – riziko výšlehu a popálení!“*
* **[BŘ ML P.9]** *„PPV ventilátor spuštěn bez vytvořeného odváděcího otvoru – kouř a teplo nemají kudy unikat.“*
* **[BŘ ML P.2]** *„Nadměrný tlak čerpadla (> 10 bar) bez jištění proudnice – hrozí pád hasiče nebo poškození hadice.“*

Volitelně lze kdykoli klávesou (např. `Tab` / tlačítko „Deník zásahu“) otevřít přehledný **chronologický přehled událostí zásahu** (jaké kroky jednotka provedla a jaká bezpečnostní upozornění nastala), bez blokování dalšího hraní.
