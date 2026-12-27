# Metodické a herní zadání výcvikové Roblox aplikace FireTrainer v2 (JPO ČR)

Tento dokument definuje kompletní zadání pro **verzi 2** výcvikového 3D simulátoru **FireTrainer** v Roblox Studio pro **Jednotky požární ochrany (JPO)** České republiky, vycházející z **Bojového řádu jednotek PO (BŘ)** a **Cvičebního řádu** (lokální podklady v [znalostni_baze.md](znalostni_baze.md) a složce [zdroje/](zdroje)).

> [!IMPORTANT]
> **Proč vzniká verze 2 (poučení z v1):**
> První verze selhala kvůli nepropojeným skriptům mimo Rojo (skryté zavaděče v `.rbxlx`, nespouštěný `NozzleController`), nefunkční logice proudění vody (ventil rozdělovače nešel otevřít, hadici C nebylo možné spojit s proudnicí v ruce), křehkému hádání hitboxů na cizích modelech CAS a absenci klíčových prvků (role, scénáře, termokamera, dýchací technika, okluze vody stěnami a přirozené následky chyb). Verze 2 je navržena od základu jako **100% Rojo-first volný taktický sandbox** s realistickou fyzikou, reálnými následky a srozumitelnou zpětnou vazbou podle BŘ.

---

## 1. Základní vize a filozofie simulátoru

* **Platforma:** Roblox Studio (Luau, 100% spravováno přes Rojo ze složky `src/`).
* **Počet hráčů:** Flexibilně **1 až 6 hráčů** (od sólového výcviku/testování až po plné **Družstvo 1+5**).
* **Herní filozofie:** **Volný taktický sandbox (Free Sandbox)** bez umělých kolejnic, bez zamykání postupu a bez nucených dialogů. Hlášení na KOPIS vybírá velitel z menu vysílačky (4.9) a hašení na ně nečeká.
  * Hra automaticky rozpoznává stav zásahu čistě z **fyzických akcí hráčů v prostoru**.
  * Taktické a bezpečnostní chyby nejsou samy o sobě trestány koncem hry, ale **reálnými fyzikálními následky** v prostředí (popálení, výšleh plamene, zpětný ráz, udušení v kouři, prasknutí hadice, poškození CAS teplem, opětovné vzplanutí) doplněnými o **instruktorské upozornění (Toast)** s odkazem na konkrétní metodický list Bojového řádu.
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
   * Ohniska: motorový prostor (krytý kapotou), kola/pneumatiky, interiér kabiny, kapalné palivo vyteklé na vozovku. Hořící louže sahá zřetelně i vedle auta, aby bylo vidět, že se do ní nesmí stříkat kompaktním proudem.
   * Specifika:
     * Zavřená kapota blokuje přímý zásah kompaktním proudem do motoru – je nutné kapotu vypáčit/otevřít ručním nářadím (Halligan/páčidlo) z bezpečného úhlu (ne přímo před čumákem kvůli riziku vystřelení plynových vzpěr/tlumičů nárazníku).
     * Kapalné palivo při teplotě nad 250 °C reaguje na přímý kompaktní proud **vzkypěním a výšlehem páry/plamene** (`ML N.5`, `ML P.2`); správný postup je roztříštěný/mlhový proud nebo chlazení z bezpečné vzdálenosti.

2. **Pohon na plyn (`CNG` / `LPG`) – `ML D.5`**
   * Ohniska + prvky: navíc tlaková nádrž (v kufru u LPG / pod podlahou u CNG), multiventil a pojistný ventil.
   * Specifika:
     * Vozidlo nese (nebo má požárem poškozenou) identifikaci LPG/CNG – nutné odhalit průzkumem.
     * Přehřátí tlakové nádoby nad kritickou mez (90–110 °C u pojistky / déletrvající sálání bez chlazení) způsobí otevření pojistného ventilu s **dlouhým směrovým výšlehem plamene** (`ML D.5`). Pokud se nádrž nechladí a plamen dále eskaluje, hrozí destrukce nádrže (BLEVE / fyzikální výbuch dle `ML N.16`).
     * **Správný postup:** Chladit tlakovou nádrž, a protože unikající plyn hoří, **nechat ho kontrolovaně vyhořet za současného chlazení okolí a nádrže** (nikdy nesfouknout samotný plamen, jinak vznikne výbušný oblak!). Pokus o uzavření multiventilu u hořícího plynu je chyba a končí popálením. Multiventil se zavírá jen u nehořícího úniku, a to pod ochranou vodní clony (120°) nebo druhého krycího proudu.

3. **Elektrické vozidlo (`EV`) – `ML D.7`**
   * Ohniska + prvky: vysokonapěťová trakční baterie v podvozku (400–800 V), volitelně nabíjecí kabel připojený k wallboxu/sloupku, servisní odpojovač HV (Service Plug / záchranářská smyčka).
   * Specifika:
     * Pokud je EV připojeno k nabíjecí stanici, není galvanicky odděleno od veřejné sítě – hašení vodou před odpojením nabíjení způsobí **riziko úrazu elektrickým proudem** (`ML D.7`, `ML N.14`).
     * Hasiči musí provést deaktivaci HV (tlačítko v kabině / servisní odpojovač pod kapotou či v kufru).
     * Baterie má vysokou tepelnou setrvačnost a sklon k **tepelnému úniku (thermal runaway)** – i po zdánlivém uhašení povrchového požáru se baterie může znovu rozhořet, pokud není její teplota na termokameře sražena pod bezpečnou mez (< 60 °C) dlouhodobým chlazením podvozku.

**U všech tří variant se hasí s nasazenou maskou IDP** (`ML N.3`, `ML N.13`). Kdo stojí u hořícího auta nebo ho hasí bez masky, dýchá toxické zplodiny, ztrácí zdraví a dostane upozornění.

* **Kroky zásahu (přehled vlevo, doporučené pořadí):**
  1. **CAS** aspoň 10 m od auta, zajištěná klíny, brzdou a majáky (`ML O.5`).
  2. **Uzavření silnice** v obou směrech, u elektromobilu v tom jediném, kterým se jezdí (`ML N.10`, `ML O.14`).
  3. **Maska IDP** nasazená dřív, než hasič k autu přistoupí, tedy už k průzkumu (`ML N.3`, `ML N.13`, `ML O.6`).
  4. **Průzkum** z obou boků auta: druh pohonu a osoby v autě (`ML O.6`, `ML D.5`, `ML D.7`).
  5. **Proud pod tlakem** připravený u auta.
  6. **Trojitá ochrana:** kromě proudu také práškový a CO2 hasicí přístroj do 10 m od auta, na zemi nebo v ruce.
  7. Dál podle pohonu:
     * benzin: vypáčit kapotu, uhasit všechna ohniska,
     * LPG: chladit nádrž vodou, plyn nechat vyhořet (nehořící únik zavřít ventilem), vypáčit kapotu, uhasit zbytek auta,
     * elektromobil: vypnout stanici a odpojit kabel, odpojit HV část, uhasit, ochladit baterii pod 60 °C a 30 s ji sledovat (ve skutečnosti nejméně 45 minut).

### Scénář B: Požár v uzavřeném prostoru – Garáž (`ML P.14`, `ML P.9`, `ML N.5`)
Samostatná nebo řadová zděná garáž s hlavními výklopnými/dvoukřídlými vraty, zadním oknem/vedlejším průchodem (možný odváděcí otvor), zaparkovaným vozidlem, hořlavinami/pneumatikami a tlakovou lahví uvnitř. Uvnitř leží osoba, kterou je třeba odnést na nosítka k vozu záchranné služby před garáží.

* **Specifika uzavřeného prostoru:**
  1. **Tepelná vrstva a zakouření:** V horní části garáže se akumuluje horký toxický kouř (`SmokeDensity` + `CeilingGasTemp`). Bez nasazené dýchací techniky (`IDP/SCBA`) uvnitř hráč rychle ztrácí vědomí/zdraví (`ML N.3`, `ML N.13`).
  2. **Kontrola dveří/vrat před vstupem:** Hráč by měl zkontrolovat teplotu vrat termokamerou (nebo pohmatem) a při otevírání stát **mimo prostor před vraty** (`ML P.14`). Prudké otevření vrat bez chlazení a přítomnosti zavodněného proudu při vysoké teplotě plynů může vyvolat **backdraft / prudký výšleh plamenů**. Vrata jdou otevřít i bez zavodněného proudu, hra to ale zapíše jako chybu (`ML P.8`).
  3. **Ochlazování kouřové vrstvy (krátké mlhové vstřiky):** Stříkání dlouhým kompaktním proudem do stropu nebo nadměrné lití mlhy zvenčí naruší tepelnou rovnováhu a přinese **opaření horkou parou** (`ML N.5`). Efektivní je krátké pulzování mlhovým proudem do horní vrstvy a postupný vstup u podlahy.
  4. **Přetlaková ventilace (PPV) – `ML P.9`:**
     * Hráč vybere přetlakový ventilátor z CAS, postaví jej před přiváděcí otvor (vrata) tak, aby kužel pokryl vstup, a spustí ho.
     * **Klíčové pravidlo `ML P.9`:** Nejprve musí být připraven zavodněný proud a **vytvořen odváděcí otvor** (otevřeno/vylomeno zadní okno nebo dveře). Spuštění PPV bez odváděcího otvoru nebo hašení zvenčí proti odváděcímu otvoru zatlačí kouř a plameny zpět na hasiče!

* **Kroky zásahu (přehled vlevo, doporučené pořadí):** CAS aspoň 10 m od garáže a zajištěná, průzkum zvenku od vrat i od zadního okna, proud pod tlakem u vrat, okno vzadu jako odváděcí otvor, vrata otevřená mimo jejich osu, vstup s maskou IDP, záchrana osoby a její předání, hašení, odvětrání ventilátorem PPV (`ML O.6`, `ML P.8`, `ML P.14`, `ML O.7`, `ML P.10`).

### Scénář C: Požár rodinného domu (`ML O.6`, `ML P.12`, `ML P.2`, `ML N.14`)
Dvoupodlažní dům u silnice. V přízemí hoří kuchyň s unikajícím plynem a obývák, v patře dětský pokoj. V ložnici v patře leží osoba.

* **Přednost:** nejdřív záchrana osob, pak zvířat a nakonec majetku (`ML O.7`). Hašení ve chvíli, kdy je v domě osoba a nikdo pro ni nejde, je chyba.
* **Kroky zásahu (doporučené pořadí, chyby mají následky):**
  1. **CAS** aspoň 10 m od domu, zajištěná klíny, brzdou a majáky (`ML O.5`).
  2. **Obhlídka okolí:** obejít dům ze všech čtyř stran ještě před vstupem.
  3. **Vypnutí energií:** hlavní vypínač na pravé straně domu, hlavní uzávěr plynu (HUP) na levé straně. Hašení vodou při zapnuté elektřině zraňuje, sražení plamene při otevřeném HUP vede k výbuchu nahromaděného plynu.
  4. **Žebřík:** vzít ho ze střechy CAS a ustavit k oknu v patře mimo plameny z okna pod ním, kolega jistí patku. Žebřík s hasičem nelze odnést.
  5. **Proud pod tlakem** připravený u vchodu ještě před otevřením dveří (`ML P.8`).
  6. **Vstup:** vypáčit dveře Halliganem, vstupovat s maskou IDP a nejméně ve dvou. Dveře jdou otevřít i bez zavodněného proudu, hra to ale zapíše jako chybu (`ML P.8`).
  7. **Záchrana osoby** z ložnice v patře: odnést ji až na nosítka k vozu záchranné služby, který velitel přivolá vysílačkou.
  8. **Hašení:** všechna čtyři ohniska v obou podlažích.
  9. **Odvětrání:** prorazit okno a vyfoukat kouř z obou podlaží ventilátorem PPV od vchodu (`ML P.10`, `ML P.12`).

### Scénář D: Únik nebezpečné látky (`ML L.1`) – rozpracovaný
Nehoda valníku na vzdáleném konci silnice, ze kterého vypadl IBC kontejner a vytéká z něj látka. Hotové je zajištění místa, záchrana řidiče, ochrana okolí a předání.

* **Kroky zásahu (doporučené pořadí podle `ML L.1`, příprava je před vstupem do zóny):**
  1. **Ustavení CAS:** aspoň 100 m od místa úniku, na návětrné straně, zádí k úniku. Hodnotí se po zařazení P, při dalším přejetí znovu.
  2. **Uzavření silnice** v obou směrech: v každém aspoň 2 kužely nebo sloupky kdekoli před zónou.
  3. **Vytyčení zóny:** páska kolem dokola, aspoň 15 m od místa úniku.
  4. **Dekontaminace:** z technické rolety vzít soupravu a postavit improvizované stanoviště na hranici zóny (15 až 23 m od úniku) na návětrné straně. Musí stát dřív, než někdo vstoupí do zóny.
  5. **Trojitá ochrana:** proud pod tlakem, práškový a CO2 přístroj připravené u hranice zóny, nejdál 23 m od úniku (`ML L.4`).
  6. **Maska IDP:** do zóny se vstupuje jen s ní.
  7. **Řidič:** vynést mimo zónu a odnést až na nosítka k vozu záchranné služby, který velitel přivolá vysílačkou.
  8. **Okolí:** varovat obyvatele domu, odpojit akumulátor vozidla, utěsnit kanálovou vpusť rychloucpávkou.
  9. **Vítr:** po 4 minutách se stočí, směr ukazuje větrný rukáv u silnice.
  10. **Oplach:** každý, kdo byl v zóně, se na dekontaminačním stanovišti opláchne.
  11. **Předání:** velitel vysílačkou přivolá předurčenou jednotku, ta za 2 minuty přijede a zastaví za první CAS. Místo převezme, až je vše ostatní splněné.
* **Zatím chybí:** účinky látky a měření, její rozpoznání a hlášení, následky chyb v zóně, jištění a hlídání vzduchu.

### Scénář E: Požár trafostanice (`ML N.14`, `ML P.25`)
Na stožárové trafostanici 22 kV hoří transformátor, pod ní vyteklý olej a tráva. Krajní vodič vysokého napětí je přetržený a leží přes krajnici na silnici.

* **Pod napětím se nehasí:** vodou se smí jen do 400 V (`ML P.25`), nevodivým hasivem jen z prostoru mimo ochranné pásmo, u stožárové stanice 7 m. Voda hasiče zraní, uhašený olej oblouk znovu zapálí. Plný proud je zakázaný do 30 m od holého vedení.
* **Spadlý vodič:** zákaz přístupu do 30 m, dokud není vedení prokazatelně vypnuté. Do 20 m působí krokové napětí: běžný krok zraňuje, krátké kroky (klávesa `C`) ne. Přiblížení pod 1,26 m je smrtelné. Krátké kroky slouží k odchodu ze zóny, metodický list je nepopisuje.
* **Kroky zásahu (doporučené pořadí):**
  1. **CAS** aspoň 30 m od vodiče a zajištěná.
  2. **Uzavření silnice** v obou směrech před zónou.
  3. **Průzkum** ze dvou stran, 30 až 70 m od vodiče: druh vedení, co hoří, číslo stanice.
  4. **Zóna 30 m** od vodiče vytyčená páskou.
  5. **Provozovatel sítě:** velitel ohlásí výsledek průzkumu a vysílačkou přivolá technika elektřiny.
  6. **Trojitá ochrana** připravená za hranicí zóny.
  7. **Vypnutí a zajištění vedení** provede technik, hasiči od něj pracoviště převezmou.
  8. **Maska IDP** u trafostanice.
  9. **Hašení:** olej na zemi CO2, transformátor na stožáru roztříštěným proudem, trávu dohasit vodou.
  10. **Předání místa** provozovateli sítě.

### Záchrana osob, padlí hasiči a Game Over
* **Nošení:** zraněnou osobu bere hasič do náruče před sebe (`E`), nebo ji táhne po zemi (`T`). Klávesou `G` ji položí. Při nošení i tažení má plné ruce, nářadí si nevezme.
* **Zdravotnická nosítka:** leží složená na střeše CAS vedle žebříku (`R`), v CAS jsou jedna.
  * **Prázdná** nese jeden hasič pod paží. `G` je položí, `R` zvedne, na střeše je `R` zase vrátí.
  * **Naložení:** položit je do 8 studů od zraněné osoby a podržet `F`. Osobu jde naložit i přímo z náruče. Stejnou klávesou se z položených nosítek sundá.
  * **S osobou** je musí nést dva, jeden u hlavy a druhý u nohou (`E` u příslušného konce). Stačí, když jde jeden, druhého táhne nebo tlačí. Protichůdná chůze se vyruší. Krok do strany otáčí jen vlastním koncem, dva kroky na opačné strany nosítka vytočí rychleji.
  * **Položení:** `G` položí jen vlastní konec. Druhý nosič stojí, dokud svůj konec také nepustí nebo dokud volný konec někdo nezvedne. Totéž platí, když jeden z nosičů padne nebo odejde ze hry.
  * **Předání:** u nosítek záchranky ho provede kterýkoli z nosičů. Prázdná nosítka zůstanou ležet a dají se použít znovu.
  * **Dům:** kolem zábradlí schodiště se nosítka se dvěma nosiči nevytočí. Z patra se osoba snáší v náruči nebo tažením a na nosítka se naloží v přízemí.
* **Padlý hasič:** kdo přijde o zdraví, zůstane ležet na místě s IDP na zádech. Vybavení, které nesl, leží kolem něj a může ho sebrat kdokoli. Sám se neobnoví a sleduje kolegy.
* **Game Over:** když padne celé družstvo, velitel zásahu (nebo kdokoli, když velitel není obsazený) zvolí pokračování ve scénáři, nebo návrat do úvodního menu. Při pokračování nastoupí hasiči u výstrojní skříně CAS bez IDP a vybavení, požár i splněné kroky zůstanou.

### Úvodní menu
Po připojení se otevře společné menu. Hráči si v něm sestaví družstvo 1+5, velitel zásahu vybere scénář a zahájí zásah pro všechny. Dokud funkce velitele není obsazená, může vybírat a zahájit kdokoli. Kdo si funkci nevybere, dostane při zahájení první volnou.

---

## 4. Detailní popis všech herních systémů

### 4.1 Příjezd a ustavení CAS
* **Začátek každého scénáře:** celé družstvo sedí v kabině CAS na začátku silnice, asi 170 m od místa zásahu (u úniku látky asi 210 m). Řídí Strojník, bez něj první hráč. Stojící vůz může převzít kterýkoli člen posádky (E).
* **Zjednodušené řízení:** W plyn, S brzda a po zastavení couvání, A/D zatáčení, mezerník brzda. Pohled za vozem, z kabiny nebo couvací (T).
* **VRZ a sváděcí rampa:** majáky (V), siréna (N), rampa `<<` (Z), `||` (X), `>>` (C). Ovládá je kdokoli z posádky, stejný stav ukazuje panel čerpadla.
* **Parkování (P):** vůz dobrzdí, zařadí P a zatáhne parkovací brzdu. Teprve potom jde vystoupit (E) a hodnotí se odstup a směr větru. Požár se vyvíjí až od této chvíle.
* **Další přejetí:** výzvou u dveří kabiny jde znovu nastoupit a dalším stisknutím P vyjet. Nejde to s připojenou hadicí, založenými klíny nebo zapnutým pomocným pohonem.
* Řidič vybírá místo a natočení CAS sám (např. před ohniskem jako krytí proti provozu, s odstupem **min. 10 m** pro běžný požár / **min. 15–30 m** při riziku výbuchu/LPG, ideálně na **návětrné straně**). Vzdálenost od místa zásahu ukazuje deska řidiče, červeně při malém odstupu.
* Jakmile CAS stojí, Strojník musí u vozidla provést základní zajištění (`ML O.5`):
  * **Zakládací klíny** (`U` u levého zadního kola) / **parkovací brzda** (bez zajištění nelze aktivovat PTO nebo vozidlo popojede).
  * **Výstražná světla a sváděcí rampa** na zádi (snižují riziko kolize AI provozu s technikou). Rampa se ovládá na panelu čerpadla vedle majáků: `<<` navádí vlevo, `||` na obě strany, `>>` vpravo, druhé stisknutí ji zhasne.
* *Následky chyb:* Zaparkování blíže než 10 m nebo po větru způsobí zaplavování okolí čerpadla kouřem a postupné přehřívání/poškození CAS + instruktorské upozornění dle `ML O.5`.

### 4.2 Ochranné prostředky (OOP) a dýchací technika (IDP / SCBA)
* Všichni zasahující si u CAS (nebo volbou výstroje) oblékají **třívrstvý zásahový oblek + přilbu + rukavice** (a případně výstražnou vestu pro řízení provozu dle `ML O.14`).
* Pro vstup do zakouřeného prostředí (garáž nebo hustý kouř u vozidla po větru) je nutné nasadit **izolační dýchací přístroj (IDP / SCBA)**:
  * Zásoba vzduchu (např. **300 bar / 1800 litrů**, zobrazováno na manometru v HUD).
  * Spotřeba vzduchu roste s fyzickou námahou (běh, práce s nářadím).
  * Při poklesu tlaku v lahvi na 55 bar začne pískat **varovná píšťala** (`Config.SCBA.WARN_PRESSURE_BAR`). U výstrojní skříně CAS jde láhev vyměnit za plnou (`F`).
  * S nasazenou maskou a prázdnou lahví se hasič dusí a ztrácí zdraví i mimo kouř.
  * Zásah bez IDP v kouři způsobuje zhoršení vidění (kašel, tmavnutí obrazu) a rychlý úbytek zdraví (`ML N.3`, `ML N.13`).

### 4.3 Zajištění místa zásahu a silniční provoz (`ML O.14`)
* Po vozovce projíždí v pravidelných intervalech AI civilní vozidla. První dojede k místu zásahu až asi 40 s po zaparkování CAS, z druhého směru o 5 s později. Do té doby je čas rozmístit kužely. Během jízdy CAS je silnice prázdná.
* Hasiči mohou z CAS vyjmout **výstražné kužely** a **vytyčovací pásku** a rozestavit je na vozovku před/za CAS.
* Kužely vytvoří dynamickou zónu zpomalení/zastavení nebo odklonu AI dopravy. Auta zastaví před každým kuželem, sloupkem i páskou ve svém pruhu a počet kusů není omezený. Bez kuželů (a bez zapnuté výstražné aleje na CAS) hrozí nebezpečné míjení či srážka AI vozidla s hasiči v jízdním pruhu (`ML N.10`, `ML O.14`).

### 4.4 Roletové skříně CAS a vybavení
Na boku CAS se nabízí vždy jen to, před čím hasič stojí, a každá věc má svou klávesu: **roleta `E`**, **IDP `P`**, **klíny `U`**, výměna láhve `F`. Odložit IDP a odebrat klíny chce delší podržení. Dveře kabiny (`E`) se nabízejí jen s prázdnýma rukama.

Na každé straně CAS je roleta s výzvou `E`. Otevře se přehled vybavení na této straně a hráč si bere **jednotlivé kusy**. Po vzatém kusu zůstane v roletě prázdné místo a nikdo jiný ho nemůže použít, dokud ho někdo nevrátí. Vrátit ho může kdokoli.
* **Levá strana:** 6× hadice B75, 6× hadice C52, 2× proudnice C52, 1× rozdělovač, přechody B-C neomezeně, 1× práškový hasicí přístroj 6 kg, 1× hasicí přístroj CO2 5 kg.
* **Pravá strana:** 1× Halligan, 1× termokamera, 1× přetlakový ventilátor, výstražné kužely a vytyčovací páska neomezeně, u úniku látky navíc rychloucpávka a dekontaminační souprava.
* **Střecha CAS:** nastavovací žebřík. Hasič musí nejdřív vylézt po žebříku na zádi vozu, teprve nahoře ho může vzít nebo vrátit.
* **Výstrojní skříň vlevo:** IDP pro každého (`P`) a neomezené tlakové láhve.
* **Po vybrání kusu** se přehled sám zavře a kus má hasič v ruce.
* **Hasič nese vždy jen jednu věc:** jeden kus vybavení, konec hadice, nebo zraněnou osobu. Kus drží viditelně v ruce, dokud ho nepoužije, neodloží na zem nebo nevrátí do CAS. S plnýma rukama další kus nevezme.
* **Odložení na zem:** klávesa `G`, sebrání `F`. Proudnice připojená na hadici se klávesou `G` položí i s hadicí, zůstane připojená a otevřená nebo zavřená, jak ji hasič nechal; zvedá se výzvou `E` na konci hadice. Vybavení padlého hasiče zůstane ležet na zemi.
* **Přetlakový ventilátor:** na zem ho postaví kliknutí i klávesa `G`. `E` ho zapne a vypne, vypnutý jde klávesou `F` odnést.
* **Hadice:** připojením se spotřebuje jeden kus. Hadice bez tlaku jde na kterémkoli konci smotat klávesou `H` a vrátit. Rozdělovač bez hadic a vypnutý ventilátor jde zvednout klávesou `F`.

#### Hasicí přístroje
Přístroj se drží v ruce, stříká po dobu držení levého tlačítka myši tam, kam míří střed kamery. Zbývající náplň ukazuje okno vpravo dole a zůstává i po odložení na zem. Vrácením do CAS se přístroj vymění za plný.

| | Práškový 6 kg | CO2 5 kg |
| :--- | :--- | :--- |
| Celá náplň, dosah | 18 s, 5,5 m | 14 s, 3 m |
| Hořící kapalina | uhasí | uhasí |
| Pevné látky (kabina, nábytek) | rychle srazí plamen | srazí pomalu |
| Motor pod otevřenou kapotou | srazí plamen | srazí plamen |
| Hořící únik plynu | srazí plamen, plyn uniká dál a tvoří výbušnou směs | neuhasí |
| Trakční baterie | neuhasí | neuhasí |

* **Hasivo nechladí:** pevná látka po sražení plamene žhne a po 25 s (prášek) nebo 12 s (CO2) se znovu rozhoří. Dokud ji hasiči nedohasí vodou, počítá se jako neuhašené ohnisko.
* **Elektřina:** prášek ani CO2 nevede proud, hašení pod napětím s nimi hasiče nezraní.
* **CO2 v domě nebo garáži** bez nasazené masky vyvolá upozornění na udušení.
* **Trojitá ochrana** v přehledu kroků je splněná, když družstvo k místu zásahu postupně připraví vodu, prášek i CO2. Připravený přístroj se pak smí použít. BŘ ML L.1 uvádí trojnásobnou požární ochranu jako vodu, pěnu a prášek, pěna ve hře není a zastupuje ji CO2.

### 4.5 Systém pokládání a spojování hadic (Walk-and-Lay) + Vodní síť
Aby nedošlo k chybám v1, je celý hadicový řetězec řešen **konektory ve světě (Sockety s `ProximityPrompt`)** a **fyzicky stabilním vykreslením pomocí lomených `Beam` segmentů kopírujících terén**:

1. **Pokládka rozdělovače:** Hráč vezme Rozdělovač, na zemi vidí průsvitný náhled a kliknutím ho položí na zem. Rozdělovač má 1× vtok B a 3× výtok (levý C, střední B, pravý C), každý s vlastním **samostatným otočným ventilem** ovladatelným přes `ProximityPrompt`!
2. **Tahání hadice (Walk-and-Lay):**
   * Hráč s nástrojem `Hadice B` nebo `Hadice C` přijde k volnému výtoku (např. `Výtlak CAS` nebo `Výtok rozdělovače`), stiskne `E` (**Připojit začátek hadice**).
   * Hadice se za hráčem vizuálně odvíjí v reálném čase, jak hráč kráčí směrem k cíli (až do max. reálné délky, např. 20 m pro jednu hadici; v případě potřeby lze napojit další díl nebo položit spojku).
   * Po příchodu k cílovému portu (vtok rozdělovače / plnicí hrdlo CAS z hydrantu) hráč stiskne `E` (**Zapojit konec hadice**).
   * **Klíčové vylepšení proti v1 (Proudnice C):** Hráč může konec natažené hadice C položit na zem jako **volnou koncovku C** (vytvoří se na zemi konektor `HoseEnd_C`) a k ní si kdykoli následně připnout proudnici (`Připojit proudnici`), NEBO si hráč s proudnicí v ruce dojde k volnému výtoku C na rozdělovači / konci hadice C a stiskne `E` pro okamžité napojení proudnice do své ruky! (Plně funkční v 1 hráči i v 6 hráčích).
   * **Vedení bez rozdělovače:** hadice B se dají spojit za sebou (až 6). Na volný konec B se klávesou `E` nasadí **přechod B-C** z levé rolety CAS a na něj hadice C (také víc za sebou), nebo rovnou proudnice. Proudnice i hadice C pasují jen na spojku C. Přechod jde nasadit i přímo na výtlak CAS, hydrant nebo střední výstup rozdělovače. Sundá se klávesou `F`, při smotání hadice B se vrátí hasiči.
   * **Nabídka připojení:** kdo drží hadici, její konec, proudnici, přechod nebo rozdělovač a přijde k odpovídající spojce, dostane výzvu `E`. Je-li v dosahu víc míst (rozdělovač), ukáže se seznam: `V` vybere další místo, `E` připojí, jde i kliknout. K nesenému konci hadice se dá připojit i ležící proudnice, přechod nebo další hadice, rozdělovač z ruky jde nasadit rovnou na ležící konec hadice B.
   * **Rozdělovač je funkční**, ať ho hasič položí kliknutím, nebo odloží klávesou `G`.
   * **Hadice B a vstup rozdělovače:** kdo nese konec hadice B, připojí ho klávesou `E` u kterékoli strany rozdělovače. Konec ležící vedle vstupu se připojí také `E`, do 6 studů se spojí sám. Hadici B jde rozvinout i opačně, od vstupu rozdělovače k výtlaku CAS, a dvě hadice B spojit uprostřed.
   * **Odpojení proudnice:** `X` nebo tlačítko v okně proudnice. Proudnice zůstane v ruce, konec hadice na zemi. U ležící proudnice je `X` ve výzvě. Dokud je proudnice nasazená, další hadice se na ten konec nenabízí. Je-li hadice pod tlakem, teče z volného konce voda.
3. **Hydrantové zásobování (`ML P.4`):** Z nedalekého podzemního/nadzemního hydrantu lze natáhnout hadici B do sacího/plnicího hrdla CAS a otevřít hydrant – tím se doplňuje 4000 l nádrž CAS.
4. **Vícevětvový graf `WaterNetworkGraph`:**
   * Počítá tlak a průtok pro každou větev současně: `Hydrant -> CAS Nádrž -> Čerpadlo -> Vedení B -> Rozdělovač -> [Větev C1, Větev B-střed, Větev C2]`.
   * Otevření nezaslepeného výtoku bez připojené hadice způsobí **volný výtok vody na zem** s velkým úbytkem zásoby a poklesem tlaku v ostatních větvích.
   * Tlakové ztráty třením rostou se skutečnou délkou natažených hadic a celkovým průtokem obou proudů.

### 4.6 Čerpadlo CAS (`PumpPanel`)
Ovládání u zadní rolety CAS klávesou `F`. Okno má podobu skutečného panelu (vzor THT CAS 30, čerpadlo PKA 3000): kola výtlaků po stranách, tři budíky (sání, výtlak NT, přívod z hydrantu), otočné ovladače, otáčkoměr, LED stav vody a páka plynu.
* **Pořadí:** zajistit vozidlo → hlavní vypínač → pomocný pohon → sání z nádrže → vývěva (zavodnění) → výtlak → tlak 6–8 bar. Bez zavodnění čerpadlo nedá tlak, delší chod nasucho hlásí instruktor.
* **Sváděcí rampa:** tlačítka `<<`, `||`, `>>` vedle ovladače výstražných světel, funguje i s vypnutým čerpadlem.
* **Regulace tlaku:** ruční plyn, nebo předvolba 4 / 6 / 8 bar.
* Vysoký tlak a přimíšení pěnidla hra nesimuluje, proto na panelu nejsou.
* **PTO (Pomocný pohon):** Lze zapnout pouze se zapnutým hlavním vypínačem, při zajištěné parkovací brzdě / klínech a při volnoběhu (do 1000 ot/min).
* **Ventil Sání z nádrže** a **Ventil Plnění z hydrantu**.
* **Ventily Výtlak B1 / B2** (hrdla na bocích zádi). Z otevřeného výtlaku bez hadice teče voda na zem a ubývá z nádrže. Zavřený rozdělovač nebo zavřená proudnice jen drží tlak.
* **Páka ručního plynu (RPM 800–2800):** Plynulá regulace tlaku na výtlaku (0–16 bar).
* **Optimální pracovní tlak:** **6–8 bar**.
  * `< 4 bar`: slabý dostřel, nedostatečná atomizace mlhy.
  * `> 10 bar`: vysoký zpětný ráz na proudnici; při `> 12 bar` hrozí **poškození / prasknutí hadice** (pokud tlak není snížen) a náhlá ztráta vody v větvi.

### 4.7 Kombinovaná proudnice C52, míření s okluzí a zpětný ráz
* **Ovládání HUD + klávesové zkratky:**
  * `LMB` / tlačítko: Otevřít / zavřít pákový ventil.
  * `Q` / `E` nebo tlačítka: Nastavení průtoku (**50, 100, 150, 200, 250 l/min**).
  * `R` nebo kolečko myši: Plynulé/stupňovité přepínání tvaru proudu:
    1. **Kompaktní proud (0°):** Letí obloukem a cestou klesá. Při 6 barech dostříkne vodorovně asi 14 m, při sklonu 15 až 30° vzhůru asi 24 m, s nižším tlakem méně. Má maximální průraznost na pevné žhnoucí jádro (`Fuel`), ohnisko hasí podobně rychle jako mlha, ale musí se do něj trefit, nízké plošné chlazení kouře. Nebezpečné na horké kapalné palivo (>250 °C) a do horkého kouře ve stropě (rozvíří páru).
    2. **Roztříštěný / mlhový proud (45°):** Dosah 9 m, plný účinek má asi do 3,5 m a dál slábne (na konci má tři čtvrtiny), na větší vzdálenost proto lépe hasí kompaktní proud. Má nejvyšší chlazení plynů a povrchových ploch (`Heat` + `CeilingGasTemp`), minimální riziko výšlehu kapalných paliv.
    3. **Ochranná vodní clona (120°):** Dosah 3 m, vytváří před hasičem (a těsně vedle něj) tepelný štít blokující 80–90 % sálavého tepla – umožňuje bezpečný přístup k LPG ventilu nebo ústup.
* **Míření a okluze:** Při stříkání se hasič i proudnice natočí ke středu kamery a voda vychází vždy v ose proudnice. Plný proud pak balisticky klesá, na větší dálku se proto míří výš. Proud vody směřuje přesně ke kurzoru/středu kamery pomocí serverem ověřeného raycastu a objemového kužele. **Zavřená kapota, dveře auta, zeď nebo zavřená vrata garáže proud zastaví** – voda se odrazí od povrchu a neuhasí vnitřní ohnisko, dokud se překážka neotevře!
* **Zpětný ráz a fyzické jištění (H2):**
  * Při průtoku `> 150 l/min` a tlaku `> 8 bar` na proudnici vzniká silný zpětný ráz (tlačí postavu vzad, rozostřuje/rozkymácí míření).
  * Pokud za hasičem stojí spoluhráč a drží interakci **"Jistit proudnici"**, zpětný ráz se plně kompenzuje.
  * Pokud hasič není jištěn (a nejde o solo režim nebo překročí kritický limit tlaku > 10 bar po dobu 3 s), postava na serveru spadne na zem, proudnice se vytrhne a chaoticky stříká kolem sebe, dokud ji nezavře nebo někdo nesníží tlak.

### 4.8 Termokamera (TIC)
* Nástroj dostupný z CAS (`Termokamera`).
* Dokud ji hasič drží v ruce, svítí vlevo dole displej s živým obrazem. Obraz je v odstínech šedi (bílá je horká), lidé jsou proto venku a v chladné místnosti světlejší než okolí, vedle ohně naopak tmavší než rozpálená podlaha. Nejteplejší místa displej barví:
  * `od 150 °C`: žlutá (zahřátý plech, skryté ohnisko).
  * `od 320 °C`: oranžová.
  * `od 430 °C`: červená (aktivní hoření).
  * Kouř obraz neruší, přes sklo ale termokamera nevidí.
* Uprostřed displeje termokamery je **křížový bodový teploměr** ukazující přesnou teplotu zaměřeného povrchu v `°C` (funguje i přes kouř, takže VZ najde ohniska i hledané osoby v zakouřené garáži!).

### 4.9 Vysílačka velitele
Otevírá se klávesou `1` nebo tlačítkem vedle horní lišty. Má ji velitel zásahu. Když funkce není obsazená nebo velitel padl, může ji použít kdokoli z družstva, ostatní vidí jen displej s provozem. Vše se vybírá z menu, nic se nepíše ani neříká.

* **Hlášení v pořadí:** příjezd na místo `02`, výsledek průzkumu, lokalizace `03`, likvidace `04`, předání místa `57` majiteli, `58` uživateli nebo `59` Policii ČR, odjezd `05`. Čísla jsou z Řádu rádiových komunikací HZS ČR (2020), příloha č. 3.
* **Výsledek průzkumu a přivolání složky** začínají kódem `09` (žádost o spojení), KOPIS vyzve velitele a ten předá zprávu.
* **Průzkum:** velitel vybere, co se stalo a zda jsou ohrožené osoby. Jde to až po splnění kroku průzkumu a nesprávná volba neprojde.
* **Lokalizace a likvidace** podle vyhlášky č. 247/2001 Sb., § 15. Ve hře: lokalizace, když hoří nejvýš polovina původních ohnisek (v domě i se zavřeným plynem), likvidace po uhašení všech ohnisek, u LPG až po zastavení úniku a u elektromobilu po ochlazení baterie.
* **Únik látky:** lokalizace a likvidace požáru se nehlásí, místo přebírá předurčená jednotka. Ta přijede 2 minuty po přivolání.
* **Složky:** záchranná služba `22`, Policie ČR `21`, hasiči na nebezpečné látky `20`, technik elektřiny `25`, technik plynu `24`. Na místě nejsou od začátku, přijedou po přivolání (zkrácený čas) a velitel může jejich příjezd ohlásit kódem.
* **Uzavřená silnice:** přivolané vozy objedou kužely i pásku, když je třeba i po krajnici. Pokud uzávěra průjezd nenechá, vůz zastaví před ní a zraněného jde předat tam.

---

## 5. Instruktorská upozornění (Toast) dle Bojového řádu

Místo pevného skóre na konci zobrazuje hra při porušení zásady stručný, neblokující **Instruktorský záznam / upozornění** v rohu obrazovky (s odkazem na ML BŘ a vysvětlením probíhajícího fyzikálního následku), např.:

* **[BŘ ML O.5]** *„CAS ustavena příliš blízko (< 10 m) nebo po větru – technika je vystavena kouři a sálavému teplu.“*
* **[BŘ ML O.5]** *„CAS není zajištěna klíny/brzdou ani výstražným osvětlením.“*
* **[BŘ ML O.14 / N.10]** *„Pracujete v neuzavřené komunikaci bez výstražných kuželů – hrozí střet s provozem.“*
* **[BŘ ML N.3 / N.13]** *„Vstup do hustého kouře bez dýchací techniky (IDP) – dochází k intoxikaci a úbytku zdraví.“*
* **[BŘ ML P.2 / N.5]** *„Vzkypění kapalného paliva kompaktním proudem! Použijte roztříštěný proud.“*
* **[BŘ ML N.3 / N.13]** *„Hasíte nebo stojíte u požáru bez masky IDP a dýcháte toxické zplodiny.“*
* **[BŘ ML P.8]** *„Otevřeli jste dveře nebo vrata do hořícího prostoru bez zavodněného proudu.“*
* **[BŘ ML O.7]** *„V domě je ještě osoba a nikdo pro ni nejde. Nejdřív osoby, potom zvířata a až nakonec majetek.“*
* **[BŘ ML D.5]** *„Plyn u ventilu hoří, multiventil teď neuzavírejte. Nechte plyn kontrolovaně vyhořet a chlaďte nádrž i okolí.“*
* **[BŘ ML D.7]** *„EV je stále připojeno k nabíjecí stanici – nebezpečí úrazu elektrickým proudem při hašení!“*
* **[BŘ ML D.7]** *„Baterie EV zůstává horká (> 60 °C) – hrozí opětovné vzplanutí (thermal runaway).“*
* **[BŘ ML P.14]** *„Otevírání vrat bez kontroly teploty / stání v ose vrat – riziko výšlehu a popálení!“*
* **[BŘ ML P.9]** *„PPV ventilátor spuštěn bez vytvořeného odváděcího otvoru – kouř a teplo nemají kudy unikat.“*
* **[BŘ ML P.2]** *„Nadměrný tlak čerpadla (> 10 bar) bez jištění proudnice – hrozí pád hasiče nebo poškození hadice.“*

Volitelně lze kdykoli klávesou (např. `Tab` / tlačítko „Deník zásahu“) otevřít přehledný **chronologický přehled událostí zásahu** (jaké kroky jednotka provedla a jaká bezpečnostní upozornění nastala), bez blokování dalšího hraní.
