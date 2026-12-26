# Implementační plán FireTrainer v2

Tento dokument slouží jako závazná cestovní mapa pro přestavbu aplikace **FireTrainer** do verze 2. Plán vychází ze zkušeností a konkrétních chyb první verze a rozděluje práci do ověřitelných fází.

---

## 0. Analýza selhání verze 1 (Postmortem)

Před zahájením kódování v2 je nutné odstranit všechny příčiny, kvůli nimž v1 nefungovala:
1. **Rozdvojený kód (`src/` vs. `.rbxlx`):** Spouštěcí skripty (`RBX_ServerLoader`, `RBX_ClientLoader`) byly uloženy jen uvnitř XML souboru `FireTrainer_Simulation.rbxlx` a vůbec nebyly v `src/`.
2. **Neinicializované moduly:** `NozzleController` nebyl z `RBX_ClientLoader` vůbec spuštěn, takže se hasiči nikdy nezobrazil HUD proudnice ani proud vody.
3. **Nemožnost dokončit vodní cestu:** `DISTRIBUTOR_OPEN` nešlo nikde ve hře přepnout na `true` (takže `GetNozzlePressure()` vždy vracel `0.0 bar`). Navíc `HadiceC` vyžadovala kliknutí na `Proudnice.Handle` drženou v ruce, což bylo v jednom hráči neproveditelné.
4. **Křehké generování hitboxů z Toolboxu:** Odhadování pozic rolet a výtlaku podle `GetExtentsSize()` selhávalo na jiných modelech CAS.
5. **Chybějící klíčové systémy:** Nebyly implementovány role, scénáře (ICE/LPG/EV ani Garáž), termokamera, IDP, okluze proudu překážkami, reálný zpětný ráz na serveru ani instruktorská upozornění.

---

## Fáze 0: Příprava prostředí a čistý základ Rojo (Prerekvizity)

* **Cíl:** Mít funkční `rojo serve` / `rojo build` pipeline a prázdné čisté `.rbxlx` bez skrytých skriptů.
* **Kroky:**
  1. Nainstalovat **Rokit** (nebo Aftman) a **Rojo 7.x** na vývojový stroj a propojit plugin Rojo v Roblox Studiu.
  2. Zálohovat případné použitelné 3D modely z `FireTrainer_Simulation.rbxlx` (pokud se mají zachovat) a odstranit všechny staré `Script` / `LocalScript` / `ModuleScript` instance uvnitř `.rbxlx`.
  3. Upravit [default.project.json](../default.project.json) tak, aby `src/server/init.server.luau` a `src/client/init.client.luau` tvořily jediné vstupní body.
  4. Založit kostru složek dle [ARCHITECTURE.md](../docs/ARCHITECTURE.md), `Config.luau`, `Types.luau` a `Remotes.luau`.
* **Ověření:** Spuštění Playtestu v Roblox Studiu vypíše čistý start serveru a klienta bez jediného `Infinite yield` nebo `WaitForChild` varování.

---

## Fáze 1: Procedurální scéna, dynamické role 1+5 a taktické ustavení CAS

* **Cíl:** Hráči (1–6) se připojí, vyberou si scénář a roli, Strojník takticky ustaví CAS a všichni se vybaví ze skříní.
* **Kroky:**
  1. Implementovat `ProceduralBuilder.luau` podle [MODEL_CONTRACT.md](../docs/MODEL_CONTRACT.md) (CAS se 4 roletami, panelem, klíny, majáky, výtlaky B1/B2 a plnicím hrdlem; silniční prostředí s hydrantem).
  2. Implementovat `RoleService.luau` + `RoleMenuController.luau`:
     * Výběr z 6 pozic (`VZ`, `S`, `H1`, `H2`, `H3`, `H4`).
     * Logika dynamického přebírání: akce patřící neobsazené roli jsou odemčeny všem hráčům.
  3. Implementovat `StagingService.luau` + `DriveService.luau` + `DriveController.luau`:
     * Příjezd s CAS na místo zásahu, živý měřič vzdálenosti na desce řidiče, hodnocení místa po zařazení P.
     * Usazení CAS na serveru + interakce klínů (`ChocksPlaced`), ruční brzdy (`HandbrakeSet`) a výstražných majáků/aleje (`BeaconsOn`).
  4. Implementovat `EquipmentService.luau`:
     * Roletové skříně CAS vydávající standardizované `Tool` nástroje a šatní skříň OOP/IDP.
* **Ověření:** 1 hráč (i 2+ hráči v lokálním multi-testu) si vybere scénář, ustaví CAS, založí klíny, zapne majáky a vyzvedne libovolné vybavení z rolet.

---

## Fáze 2: Walk-and-Lay hadice, rozdělovače a grafová vodní síť

* **Cíl:** 100% spolehlivé natažení vedení `Hydrant -> CAS -> B -> Rozdělovač -> C1 / C2 -> Proudnice` s realistickou hydraulikou.
* **Kroky:**
  1. Implementovat `WaterNetworkGraph.luau` (čistě matematický modul v `ReplicatedStorage.Shared` – snadno testovatelný unit testy i v Luau).
  2. Implementovat `HoseService.luau` (správa `WaterSocket` portů, pokládka rozdělovače s 3 samostatnými ventily L/C/R, Walk-and-Lay nesení hadice s kontrolou max. délky, možnost nechat konec hadice C na zemi nebo ihned napojit proudnici).
  3. Implementovat `HoseVisualController.luau` a `HoseCarryController.luau` (hladké terénní `Beam` hadice, změna průměru při natlakování, gejzír vody při otevřeném volném výtoku nebo prasknutí hadice).
  4. Implementovat `PumpService.luau` a `PumpPanelController.luau` (PTO podmíněné klíny/brzdou, ventily sání/plnění/výtlaků B1/B2, ruční plyn RPM, ručičkový manometr 0–16 bar, zvuk čerpadla).
* **Ověření:** Jeden hráč sám natáhne hadici B, položí rozdělovač, natáhne hadici C, napojí proudnici, otevře ventily na rozdělovači i čerpadle a vidí stabilní tlak na proudnici `6–8 bar`. Otevření nezaslepeného výtoku způsobí pokles tlaku a výtok vody na zem. Překročení `12 bar` poškodí hadici.

---

## Fáze 3: Okluzní proudnice, oheň, zpětný ráz a termokamera (TIC)

* **Cíl:** Fyzicky věrný boj s požárem, práce s různými tvary proudu a odhalování skrytých ohnisek termokamerou.
* **Kroky:**
  1. Implementovat `NozzleController.luau` + `NozzleServerService.luau`:
     * Ovládání průtoku (`50–250 l/min`), tvaru proudu (`Compact 0°` / `Fog 45°` / `Shield 120°`) a páky ventilu.
     * Serverový svazkový raycast podle kamery hráče s okluzí o kapoty, dveře a zdi.
     * Vizuální vodní paprsek/mlha/clona zkracující se při nárazu na překážku.
     * Serverem řízený zpětný ráz + blízkostní interakce H2 **„Jistit proudnici“** (bez jištění při > 150 l/min a > 8–10 bar dojde k pádu hasiče).
  2. Implementovat `FireService.luau` (teplota `Heat`, palivo `Fuel`, samovolné rozhořívání žhnoucích zbytků, vzkypění kapalných paliv kompaktním proudem nad 250 °C).
  3. Implementovat `HandToolController.luau` (`Halligan` pro otevření zaseknuté kapoty/dveří, pokládání kuželů a pásky).
  4. Implementovat `ThermalCameraController.luau` (`ViewportFrame` FLIR obraz s barevnou mapou teplot a bodovým teploměrem v °C).
* **Ověření:** Zavřená kapota blokuje kompaktní proud; termokamera odhalí bílé/červené jádro pod kapotou; po vypáčení kapoty Halliganem z boku jde motor uhasit. Spoluhráč jistící zezadu eliminuje zpětný ráz.

---

## Fáze 4: Scénář Požár auta (`ICE`, `LPG/CNG`, `EV`) a AI provoz

* **Cíl:** Kompletní taktické varianty automobilových požárů podle metodických listů `D.5`, `D.7`, `O.14` a `N.10`.
* **Kroky:**
  1. Vytvořit šablony vozidel `ICE`, `LPG/CNG` a `EV` v `ScenarioService.luau` / `ProceduralBuilder.luau`.
  2. **Logika `LPG/CNG`:** Sledování teploty tlakové nádrže, směrový výšleh pojistného ventilu nad kritickou mezí, chlazení nádrže, uzavření multiventilu (chráněno požadavkem na bezpečné tepelné podmínky nebo **vodní clonu 120°**), následky zhasnutí hořícího úniku před uzavřením ventilu (výbušná směs).
  3. **Logika `EV`:** Nabíjecí kabel u wallboxu (úraz el. proudem při hašení před odpojením), servisní odpojení HV okruhu, **thermal runaway** baterie (nutnost srazit teplotu pod 60 °C, jinak dojde ke znovuvzplanutí).
  4. **AI provoz a bezpečnostní perimetr:** Jednoduchý deterministický provoz po silnici, který zpomalí/zastaví až po rozestavení kuželů (`SafetyPerimeter`) nebo se vyhne správně označenému úseku.
* **Ověření:** Přístup k hořícímu LPG ventilu bez clony popálí hasiče; s aktivní clonou 120° druhého proudu bezpečně uzavře ventil. Hašení zapojeného EV před odpojením kabelu udělí elektrický šok a toast `ML D.7`.

---

## Fáze 5: Scénář Požár garáže, IDP (SCBA) a Přetlaková ventilace (PPV)

* **Cíl:** Uzavřený prostor s horkým kouřem, nebezpečím backdraftu, dýchací technikou a PPV dle `ML P.14`, `ML P.9` a `ML N.5`.
* **Kroky:**
  1. Model garáže (`CompartmentZone`, vrata s detekcí osy stání při otevírání, zadní okno/dveře jako odváděcí otvor, vnitřní požár + figurína osoby).
  2. Implementovat `HazardService.luau` + `ScbaController.luau`:
     * Zásoba vzduchu IDP (300 bar), spotřeba podle námahy, píšťalka při < 55 bar, dušení a ztráta zraku v kouři bez IDP.
     * Sálavé teplo + opaření parou při nesprávném hašení zvenčí nebo lití vody do horkého stropního kouře.
     * **Backdraft:** Při otevření vrat při vysokém `CeilingGasTemp` a bez připraveného proudu/pulsního chlazení nastane výšleh plamenů do prostoru před vraty.
  3. Implementovat `VentilationService.luau`:
     * Pokládání a spouštění ventilátoru PPV před přiváděcím otvorem.
     * Výpočet průtoku vzduchu: účinné čištění `SmokeDensity` a pokles `CeilingGasTemp` pouze pokud existuje otevřený **odváděcí otvor** a vítr nefouká silně proti němu (`ML P.9`).
* **Ověření:** Vstup do zakouřené garáže bez IDP způsobí poškození a toast `ML N.13`; s IDP a termokamerou lze najít figurínu i ohnisko; otevření zadního okna + spuštění PPV viditelně vyčistí kouř.

---

## Fáze 6: Instruktor BŘ (`InstructorService`), Deník zásahu a finální ladění

* **Cíl:** Kompletní neblokující zpětná vazba, zvuková kulisa a ověření stability pro 1 až 6 hráčů.
* **Kroky:**
  1. Dopracovat všechna pravidla v `InstructorRules.luau` s antispamovým cooldownem (aby se stejný toast neopakoval každou sekundu) a ukládáním do **Deníku zásahu** (`Tab`).
  2. Přidat základní zvuky (čerpadlo podle RPM, syčení páry, proud vody, výstražná píšťalka IDP, alarm LPG/výbuchu, PPV ventilátor).
  3. **Integrační testování (Roblox Studio Local Server):**
     * **Test A (1 hráč – Solo Sandbox):** Projít celý scénář `LPG auto` i `Garáž` od ustavení CAS přes hadice, čerpadlo, nářadí, termokameru a PPV až po úplné uhašení bez jediného zablokování.
     * **Test B (4–6 hráčů – Co-op 1+5):** Ověřit synchronizaci hadic, rozdělení rolí (Strojník vs. H1/H2 vs. H3/H4), vzájemné jištění proudnice a souběžný provoz 2 proudů C z jednoho rozdělovače.
     * **Test C (Negativní testy chyb):** Ověřit fyzikální následky a toasty pro všechny chyby (CAS < 10 m, bez kuželů, bez IDP, > 12 bar, kompaktní proud na horkou kapalinu, EV na nabíječce, PPV bez výstupu).
