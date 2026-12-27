# Technická architektura FireTrainer v2 (Roblox Studio + Rojo)

Tento dokument popisuje čistou, plně modulární architekturu verze 2 navrženou tak, aby **100 % zdrojového kódu a herní logiky žilo v repozitáři (`src/`)** pod správou **Rojo** (`default.project.json`), bez jakýchkoli skrytých skriptů uvnitř souboru `.rbxlx`.

---

## 1. Struktura repozitáře a `default.project.json`

Všechny soubory v `src/` používají konvenci Rojo (`*.server.luau`, `*.client.luau`, `*.luau` pro moduly) a přísné typování (`--!strict`):

```text
FireTrainer/
├── default.project.json          # Rojo mapování do ReplicatedStorage, ServerScriptService, StarterPlayerScripts
├── Instruction.md                # Metodické a herní zadání v2
├── znalostni_baze.md             # Rejstřík dokumentů BŘ (zdroje/)
├── docs/
│   ├── ARCHITECTURE.md           # Tento dokument
│   ├── MODEL_CONTRACT.md         # Kontrakt 3D modelů, tagů a atributů + procedurální fallback
│   └── IMPLEMENTATION_PLAN.md    # Fázovaný plán přestavby a akceptační testy
└── src/
    ├── shared/                   # ReplicatedStorage.Shared (sdíleno serverem i klientem)
    │   ├── Config.luau           # Veškeré fyzikální konstanty, prahy BŘ, texty upozornění
    │   ├── Types.luau            # Sdílené Luau typy (RoleId, BranchState, FireZone, ScenarioDef...)
    │   ├── WaterNetworkGraph.luau# Čistě funkční řešič tlaků, průtoků, ztrát a zásobování
    │   ├── RoleCatalog.luau      # Definice rolí 1+5 (VZ, S, H1..H4) a oprávnění
    │   ├── RadioCatalog.luau     # Vysílačka: kódy hlášení, složky k přivolání, výsledky průzkumu, kdo smí vysílat
    │   ├── ScenarioCatalog.luau  # Seznam scénářů pro úvodní menu i server
    │   ├── Arrival.luau          # Zda je družstvo ještě na cestě
    │   ├── Cordon.luau           # Jak velkou část obvodu kolem místa uzavírá páska
    │   ├── FireLook.luau         # Velikost plamene a síla zásahu vodou (herní obraz i termokamera)
    │   ├── TrafoLine.luau        # Vzdálenost od spadlého vodiče (server i klient)
    │   ├── WaterJet.luau         # Balistická dráha plného proudu (server i klient)
    │   ├── Zones.luau            # Hráč v zakouřeném prostoru, přiváděcí a odváděcí otvory budovy
    │   ├── InstructorRules.luau  # Katalog pravidel BŘ (ML kódy, texty toastů, cooldowny)
    │   └── Net/
    │       └── Remotes.luau      # Jednotná definice a získání RemoteEvent / RemoteFunction
    ├── server/                   # ServerScriptService.Server
    │   ├── init.server.luau      # JEDINÝ serverový vstupní bod (nahrazuje skrytý RBX_ServerLoader)
    │   ├── Core/
    │   │   ├── RoleService.luau          # Dynamická správa rolí 1+5 a odemykání neobsazených funkcí
    │   │   ├── EquipmentService.luau     # Sklad vybavení CAS po kusech, odložení na zem, nástroje, OOP/IDP
    │   │   ├── InstructorService.luau    # Detekce porušení BŘ, throttling toastů, deník událostí
    │   │   ├── ProceduralBuilder.luau    # Fallback stavitel CAS, aut, garáže a nástrojů (když chybí v Workspace)
    │   │   ├── ModelKit.luau             # Stavebnice detailních modelů z Partů (bez externích assetů)
    │   │   ├── VehicleParts.luau         # Kola a registrační značky
    │   │   ├── CasBuilder.luau           # Vzhled CAS 20
    │   │   ├── CarBuilder.luau           # Vzhled osobního auta
    │   │   ├── HouseBuilder.luau         # Dvoupodlažní rodinný dům pro scénář požáru domu
    │   │   ├── IncidentBuilder.luau      # Nehoda valníku pro scénář úniku látky
    │   │   ├── TrafoBuilder.luau         # Vedení vn, stožárová trafostanice a spadlý vodič
    │   │   ├── StretcherBuilder.luau     # Rozložená zdravotnická nosítka
    │   │   ├── VanBuilder.luau           # Dodávky složek: záchranná služba s nosítky, policie, technici
    │   │   ├── RoutePlanner.luau         # Trasa vozu po silnici kolem kuželů, pásky a CAS (čistý výpočet)
    │   │   ├── ServiceVehicle.luau       # Příjezd přivolané složky po silnici a volné místo k zaparkování
    │   │   ├── UnitTruckBuilder.luau     # Vůz předurčené jednotky odvozený z CAS
    │   │   ├── DeconBuilder.luau         # Improvizované dekontaminační stanoviště
    │   │   └── FirefighterOutfit.luau    # Výstroj hasiče a tři stavy IDP
    │   ├── Simulation/
    │   │   ├── ScenarioService.luau      # Načítání/reset scénářů (Auto ICE/LPG/EV, Garáž, Dům, Únik látky), vítr, provoz
    │   │   ├── LobbyService.luau         # Úvodní menu: družstvo, volba scénáře, společné zahájení
    │   │   ├── CasualtyService.luau      # Padlí hasiči: tělo na místě, Game Over, nový nástup u CAS
    │   │   ├── StretcherService.luau     # Nosítka: střecha CAS, naložení osoby, nesení ve dvou, předání
    │   │   ├── HouseService.luau         # Požár domu: obhlídka, elektřina, plyn, vstup, plnění kroků
    │   │   ├── IncidentService.luau      # Únik látky: CAS, zóna, řidič, okolí, vítr, předání
    │   │   ├── TransformerService.luau   # Požár trafostanice: zóna, krokové napětí, provozovatel sítě, vypnutí, předání
    │   │   ├── ChecklistService.luau     # Kroky zásahu u hořícího auta (benzin, LPG, elektromobil), garáže a část kroků domu
    │   │   ├── RadioService.luau         # Vysílačka velitele: platnost hlášení, hovor s KOPIS, přivolání složek
    │   │   ├── LadderService.luau        # Ustavení a odnesení nastavovacího žebříku
    │   │   ├── DriveService.luau         # Posádka v kabině CAS, jízda na místo zásahu, zařazení P
    │   │   ├── StagingService.luau       # Postavení CAS na scénu, hodnocení místa po dojezdu, klíny, majáky
    │   │   ├── HoseService.luau          # Správa portů (Socketů), rozdělovačů, Walk-and-Lay napojení
    │   │   ├── PumpService.luau          # Serverová smyčka WaterNetworkGraph, tlak, prasknutí hadic, hydrant
    │   │   ├── FireService.luau          # Multi-uzlový oheň, šíření, tepelná vrstva garáže, zpětné vzplanutí
    │   │   ├── NozzleServerService.luau  # Autorita míření (raycast+kužel+okluze), zásah ohně, zpětný ráz na serveru
    │   │   ├── ExtinguisherService.luau  # Práškový a CO2 přístroj: náplň, dosah, trojitá ochrana u místa zásahu
    │   │   ├── HazardService.luau        # Sálavé teplo, dýchání bez IDP, elektřina EV, LPG BLEVE, AI provoz
    │   │   └── VentilationService.luau   # Přetlaková ventilace (PPV), proudění vzduchu, odvod kouře
    └── client/                   # StarterPlayer.StarterPlayerScripts.Client
        ├── init.client.luau      # JEDINÝ klientský vstupní bod (nahrazuje skrytý RBX_ClientLoader)
        ├── Controllers/
        │   ├── StartMenuController.luau  # Úvodní menu (tlačítko Menu ho otevře i během zásahu)
        │   ├── ObjectiveController.luau  # Přehled kroků zásahu vlevo, pro každý scénář a pohon auta
        │   ├── RoleMenuController.luau   # Horní lišta: role 1+5, tlačítko menu
        │   ├── RadioController.luau      # Okno vysílačky (1): displej, hlášení, složky, výsledek průzkumu
        │   ├── DriveController.luau      # Řízení CAS, deska řidiče, VRZ, sváděcí rampa, kamera
        │   ├── HoseVisualController.luau # Klientem renderované lomené Beam segmenty hadic podle terénu
        │   ├── HoseCarryController.luau  # Náhled délky a napnutí při tažení hadice (Walk-and-Lay)
        │   ├── PumpPanelController.luau  # Okno panelu čerpadla: budíky, otočné ovladače, kola výtlaků, páka plynu
        │   ├── WaterSpillController.luau # Voda tekoucí na zem z otevřeného hrdla bez hadice (atribut `SpillLpm`)
        │   ├── DistributorPanelController.luau # Okno rozdělovače: páka každého výstupu, klávesy J / K / L
        │   ├── CasPromptController.luau  # Bok CAS: nabízí jen výzvu, před kterou hasič stojí; dveře jen s prázdnýma rukama
        │   ├── ConnectController.luau    # Nabídka připojení (E, výběr místa V) pro vše, co má hadicovou spojku
        │   ├── NozzleController.luau     # HUD proudnice, míření kamerou, částice proudu, kamerový ráz
        │   ├── AimCameraController.luau  # 3. osoba s proudnicí nebo hasicím přístrojem: kamera přes pravé rameno
        │   ├── WaterAimController.luau   # Kroužek v místě dopadu vody nebo hasiva, u hořícího auta řádek, co proud zasahuje
        │   ├── TrafoController.luau      # Vzdálenost od spadlého vodiče, krátké kroky (C)
        │   ├── FireEffectsController.luau # Plamen, pára a kouř při zásahu vodou (podle WaterLpm)
        │   ├── ThermalCameraController.luau # Displej termokamery, stupnice a bodový teploměr
        │   ├── ScbaController.luau       # HUD tlaku a stavu IDP, maska (M), zorník, akustický varovný signál, efekt kouře
        │   ├── ExtinguisherController.luau # Hasicí přístroj: držení páky, náplň, oblak hasiva
        │   ├── EquipmentController.luau  # Roleta CAS s přehledem kusů, odložení nástroje na zem
        │   ├── CarryController.luau      # Paže hasiče při nošení a tažení osoby a nosítek, klávesa G
        │   ├── StretcherController.luau  # Vstup nosiče, vyhlazení polohy nosítek a nosičů, chůze nohou
        │   ├── CasualtyController.luau   # Obrazovka padlého hasiče a Game Over
        │   ├── HandToolController.luau   # Ovládání nářadí (Halligan na kapotu/dveře, kužely, PPV, klíny)
        │   ├── FanController.luau        # Otáčení vrtule přetlakového ventilátoru
        │   ├── VehicleLightsController.luau # Blikání majáků a boční osvětlení CAS
        │   └── ToastController.luau      # Instruktorské toasty BŘ + Deník zásahu (Tab)
        └── UI/
            ├── ThermalScene.luau         # Obraz termokamery: okolní díly obarvené podle teploty
            └── Theme.luau                # Jednotná paleta barev, typografie a UI komponenty
```

### Klíčová změna v `default.project.json`
`StarterPlayerScripts.Client` obsahuje `init.client.luau` (Rojo ho automaticky zkompiluje jako `LocalScript` s vnořenými `ModuleScript`y) a `ServerScriptService.Server` obsahuje `init.server.luau` (`Script`). Tím odpadá jakákoli nutnost ručně vkládat loader skripty do `.rbxlx`.

---

## 2. Princip autority a síťové komunikace

* **Server je jediná autorita (Server-Authoritative):**
  * Všechny fyzikální veličiny (tlaky v bar, průtoky, hladina v nádrži, teploty uzlů ohně, hustota kouře, zásoba vzduchu v IDP, zdraví hráče, stav ventilů a zapojení hadic) počítá a ukládá výhradně server.
  * Klient nikdy nemění atributy přímo; odesílá přes `RemoteEvent` pouze **záměr hráče** (např. *„přepni ventil proudnice“*, *„zvyš otáčky o +100 RPM“*, *„stříkám tímto směrem“*).
  * Server vždy ověří:
    1. Že hráč je naživu a má oprávnění (role mu patří nebo je daná role neobsazená).
    2. Že se fyzicky nachází v dosahu objektu (u čerpadla, rozdělovače, portu, dveří), pokud jde o manipulační akci.
    3. Že vstupní data (`number`, `Vector3`, `CFrame`) nejsou `NaN` ani mimo povolený rozsah.

* **Replikace stavu:**
  * Globální stav zásahu (režim, vítr, scénář) -> `ReplicatedStorage.SimulationState` (atributy). Úvodní menu používá `Phase` (`"Lobby"` \| `"Running"`), `RunId` (roste s každým zahájením), `GameOver` (padlo celé družstvo; `Continue` a `ToLobby` přijme server jen tehdy a od velitele), `PickedId` a `PickedVariant`.
  * Vybavení v CAS -> `ReplicatedStorage.CasStock`, atribut na každý druh (počet kusů, `-1` = neomezeně). Počty a strany vozu určuje `EquipmentCatalog.luau`, náhledy modelů jsou v `ReplicatedStorage.EquipmentModels`.
  * Postavy se neobnovují samy (`Players.CharacterAutoLoads = false`), vytváří je `CasualtyService` a `LobbyService`. Padlý hráč má atribut `Down`, postava s osobou v rukou atribut `CarryMode` (`"Arms"` \| `"Drag"`).
  * Vysílačka -> `ReplicatedStorage.Radio`, atributy `Reported_<kód>`, `Reported_Survey`, `Reported_Handover`, `Called_<složka>`, `Here_<složka>` a `Busy` (probíhá hovor); děti `StringValue` jsou přepis provozu.
  * Obsazení rolí -> `ReplicatedStorage.RoleAssignments`. Role se po připojení nepřidělují samy: hráč si ji vybere v menu, nebo dostane první volnou při zahájení.
  * Síťová vodní topologie (jednotlivé uzly a větve) -> `ReplicatedStorage.WaterBranches` (podsložky pro `Pump`, `LineB`, `Distributor`, `LineC1`, `LineC2`, `SupplyB`, každá se svými atributy `Pressure`, `Flow`, `Open`, `Connected`, `Length`, `Burst`).
  * Stav jednotlivých proudnic -> přímo atributy na konkrétní instanci `Tool` (`Proudnice`), viz [MODEL_CONTRACT.md](../docs/MODEL_CONTRACT.md), aby mohly současně fungovat 2 nezávislé proudy C1 a C2.
  * Ohniska, kouřové zóny a tepelné objekty -> přímo atributy na příslušných `BasePart` / `Model` ve `Workspace` (`Heat`, `Fuel`, `SurfaceTemp`, `SmokeDensity`, `IsOpen`, `ThermalCategory`).

### Katalog síťových událostí (`src/shared/Net/Remotes.luau`)
Všechny události jsou vytvářeny v `ReplicatedStorage.Remotes`:

| Název RemoteEventu | Směr | Payload (argumenty) | Účel |
| :--- | :--- | :--- | :--- |
| `SelectRole` | Client → Server | `roleId: string` | Volba/změna role (`VZ`, `S`, `H1`..`H4`). |
| `SelectScenario` | Client → Server | `scenarioId: string, variant: string` | Přímé spuštění nebo reset scénáře podle `ScenarioCatalog`. Přijme se jen od velitele (nebo od kohokoli, dokud je `VZ` volný). |
| `LobbyAction` | Client → Server | `action: "LeaveRole" \| "Join" \| "Pick" \| "Start" \| "Continue" \| "ToLobby", scenarioId: string?, variant: string?` | Úvodní menu. `Pick` a `Start` přijme server jen od velitele; `Start` doplní volné role, postaví scénu a celé družstvo nastoupí znovu. |
| `ToggleCasFeature` | Client → Server | `feature: "Handbrake" \| "Chocks" \| "Beacons" \| "Alley", value: string?` | Zajištění CAS klíny, brzdou nebo zapnutí majáků. `Alley` nastaví sváděcí rampu, `value` je `"Off" \| "Left" \| "Both" \| "Right"`. |
| `DriveAction` | Client → Server | `action: "Park" \| "Release" \| "TakeWheel" \| "Exit" \| "Siren"` | Kabina CAS: zařazení P, vyjetí, převzetí volantu, vystoupení a siréna. Přijme se jen od posádky. |
| `EquipGear` | Client → Server | `gearType: "PPE" \| "SCBA" \| "Vest" \| string` | Oblečení OOP/IDP nebo vzetí kusu ze skladu CAS bez kontroly vzdálenosti (používají testy). |
| `CasLocker` | Client → Server | `action: "Take" \| "Return", toolName: string` | Vzetí nebo vrácení jednoho kusu u rolety na příslušné straně CAS. |
| `DropTool` | Client → Server | – | Odložení nesené věci na zem (klávesa G). Kusy z `EquipmentService.Placers` se rovnou postaví funkční. |
| `ToggleScbaMask` | Client → Server | – | Nasazení nebo sejmutí masky IDP (jen s přístrojem na zádech). |
| `PlaceEquipment` | Client → Server | `equipKind: "Rozdelovac" \| "PPV" \| "Kuzel" \| "Paska" \| "Zebrik", cframe: CFrame` | Položení rozdělovače, PPV ventilátoru nebo kuželu na zem, ustavení žebříku pod okno. |
| `SocketAction` | Client → Server | `socketId: string, action: "AttachHose" \| "ToggleValve" \| "AttachNozzle" \| "PickUpEnd" \| "PickUpNozzle" \| "RollUp" \| "AttachAdapter" \| "DetachAdapter" \| "DetachNozzle" \| "JoinLaidEnd" \| "AttachDistributor" \| "AttachLoose"` | Univerzální interakce s portem `WaterSocket`. |
| `DropHoseEnd` | Client → Server | `worldPos: Vector3` | Položení volného konce nesené hadice C/B na zem; bez nesené hadice položí připojenou proudnici i s hadicí (model s tagem `LaidNozzle`). |
| `UpdatePumpControl` | Client → Server | `control: string, value: any` | Ovládání panelu čerpadla: `MainPower`, `PtoActive`, `VacuumAuto`, ventily, `Rpm`, `TargetBar` (0 = ruční plyn). |
| `UpdateNozzleControl`| Client → Server | `control: "Open" \| "Flow" \| "Pattern", value: any` | Změna nastavení aktivní proudnice v ruce hráče. |
| `AimNozzle` | Client → Server | `origin: Vector3, dirUnit: Vector3` | Směr míření proudnice (15 Hz při otevřeném ventilu). |
| `SetBraceTarget` | Client → Server | `targetUserId: number?` | Zapnutí/vypnutí fyzického jištění střelce spoluhráčem H2. |
| `LayVictim` | Client → Server | – | Položení osoby, kterou hráč nese nebo táhne, nebo jeho konce nosítek (klávesa G). |
| `StretcherMove` | Client → Server | `move: Vector3` | Kam chce nosič nosítek jít (vodorovný směr ve světě, délka nejvýš 1). Polohu počítá server ve `StretcherMotion.luau`. |
| `InteractHazardPoint`| Client → Server | `targetPart: BasePart` | Použití Halliganu (kapota/okno/vrata), uzavření LPG ventilu, odpojení EV. |
| `RadioAction` | Client → Server | `action: "Status" \| "Survey" \| "Call" \| "Arrived", id: string, persons: boolean?` | Vysílačka: kód hlášení, výsledek průzkumu, přivolání složky a ohlášení jejího příjezdu. Přijme se jen od velitele, nebo od kohokoli, když velitel není nebo padl. |
| `InstructorToast` | Server → Client | `ruleId: string, mlCode: string, message: string, severity: string` | Zobrazení instruktorského upozornění BŘ a zápis do Deníku zásahu. |

---

## 3. Jádro klíčových technických subsystémů

### 3.1 `WaterNetworkGraph` (Vícevětvová hydraulika)
Na rozdíl od jednoduchých proměnných v v1 řeší v2 vodní síť jako **orientovaný graf**:

```text
[Hydrant (volitelný)] ──(SupplyB)──▶ [Nádrž CAS 4000 l]
                                           │
                                     (Sání + PTO)
                                           ▼
                                    [Čerpadlo CAS]
                                     │          │
                              (Výtlak B1)  (Výtlak B2 - volný/záložní)
                                     │
                                 (Hadice B)
                                     ▼
                               [Rozdělovač]
                          ┌──────────┼──────────┐
                    (Ventil L)  (Ventil C)  (Ventil P)
                          │          │          │
                     (Hadice C1) (Hadice B) (Hadice C2)
                          ▼          ▼          ▼
                   [Proudnice 1] [Volný]  [Proudnice 2]
```

* **Výpočet v každém kroku (`10 Hz` pro stabilní replikaci, spotřeba podle `dt`):**
  1. **Přívod do nádrže:** Pokud je připojen aktivní hydrant a otevřen ventil plnění, doplňuje nádrž (např. `600–800 l/min` podle tlaku sítě) až do kapacity `4000 l`.
  2. **Výtlak čerpadla:** Pokud `PTO == true` a `TankValve == true` a `TankLevel > 0` a čerpadlo je zavodněné (`Primed`, zajistí vývěva):
     * Základní tlak $P_{pump}$ vychází z křivky otáček (`800–2800 RPM` → `1.5–14.0 bar`), dynamicky klesá při vysokém celkovém odběru (kavitace / pokles při otevření volného hrdla bez hadice).
  3. **Ztráty třením a rozdělení průtoku:**
     * Každý hadicový segment má skutečnou délku `L` (z pozic portů).
     * Tlaková ztráta v úseku $\Delta P = k_{type} \cdot \left(\frac{L}{20}\right) \cdot \left(\frac{Q}{Q_{ref}}\right)^2$.
     * Každá otevřená větev za rozdělovačem dostává výsledný tlak na proudnici $P_{nozzle} = \max(0, P_{dist} - \Delta P_C)$.
  4. **Volný výtok (nezapojená hadice / prasklá hadice):**
     * Otevřený ventil bez připojené hadice nebo prasklá hadice (`Burst = true` při trvalém tlaku `> 12 bar`) způsobí masivní únik vody (`400–600 l/min`), vizuální gejzír částic na místě úniku a pokles tlaku v celé síti.

### 3.2 `HoseService` + `HoseVisualController` (Walk-and-Lay bez fyzických glitchů)
* **Proč ne `RopeConstraint`?** V Robloxu `RopeConstraint` mezi dvěma díly nebo s postavou způsobuje škubání, zasekávání o kolize a vypadá jako tenká rovná struna.
* **Řešení v2:**
  * Server eviduje pouze logický záznam hadice: `{ Id, Type = "B"|"C", StartSocket, EndSocketOrCarrier, ControlPoints: {Vector3}, Sections, Joints, MaxLength, CurrentLength, Pressure, Burst }`.
  * Během nesení hadice (`Carrier = Player`) server vzorkuje pozici hráče každých ~2.5 studs do `ControlPoints` (omezuje délku na max. `20 m` na hadici; při natažení na maximum zastaví další prodlužování a upozorní HUDem, že je třeba hadici položit nebo napojit další díl).
  * **Klient** vykresluje hadice lokálně pomocí sítě plynulých `Beam` segmentů (s texturou požární hadice, šířkou měnící se podle tlaku – plochá prázdná hadice vs. kulatá natlakovaná hadice!) ukotvených na terén pomocí lehkého raycastu dolů (`-Y`). Výsledek: **0 fyzikálních kolizí, 0 lagů serveru, realistické ležení hadice po cestě, kudy hasič skutečně šel.**
  * **Pohyb s připojenou proudnicí a odložení:**
    * Když má hráč v ruce `Proudnice` napojenou na koncovku hadice C (`AttachedSocketId`), koncový bod hadice plynule sleduje ruku hasiče až do vyčerpání délky hadice (`20 m` od rozdělovače). Při dosažení maximální délky server jemně omezí další vzdalování hráče od rozdělovače a zobrazí upozornění na napnutou hadici.
    * Pokud hráč proudnici schová do batohu nebo odpojí (`Q` / tlačítko odpojit), koncovka hadice C s připojenou proudnicí zůstane ležet na zemi na daném místě jako aktivní `WaterSocket`, odkud ji může kdokoli znovu zvednout.

### 3.3 `NozzleServerService` + `FireService` (Okluze, kužel a kompartmentální oheň)
* **Míření a okluze:**
  * Klient s proudnicí posílá při otevřeném ventilu směrový vektor kamery/zaměřovače (omezeně 15–20 Hz).
  * Server spočítá původ z ústí proudnice a provede **svazek raycastů (střed + obvod kužele)** proti prostředí:
    * Pokud raycast narazí na zavřenou kapotu, dveře auta, zeď nebo zavřená vrata garáže, voda **nezasáhne** ohniska skrytá za překážkou (pouze ochlazuje vnější povrch zasaženého dílu).
    * Klient dostane přesný dopadový bod / dosah pro zkrácení vodního paprsku (voda se vizuálně rozpráší o překážku).
* **Kompartmentální model ohně a kouře:**
  * Každé ohnisko (`FireNode`) má:
    * `Fuel` (0–100 %, pevné hořlavé jádro),
    * `Heat` (°C, aktuální teplota jádra),
    * `IgnitionTemp` (teplota samovznícení – pokud `Fuel > 0` a `Heat` klesne pod `IgnitionTemp`, plamen zhasne, ale při vysoké zbytkové teplotě okolí nebo u **EV baterie** může dojít k opětovnému rozhoření / thermal runaway!),
    * `FuelClass`: `"Solid"` | `"Liquid"` | `"GasLeak"` | `"BatteryHV"`.
  * Každý uzavřený prostor (garáž / kabina) má objekt `CompartmentZone` s:
    * `CeilingGasTemp` (°C – teplota horké kouřové vrstvy pod stropem),
    * `SmokeDensity` (0–1),
    * `OxygenLevel` (pro simulaci dušení požáru vs. backdraftu při náhlém otevření vrat).

* **Hasicí přístroje:** klient posílá remote `UseExtinguisher` se směrem, dokud hasič drží páku (10 Hz, bez zprávy se do 0,5 s uvolní). `ExtinguisherService` ubírá `Charge` (%) nástroje a zapisuje `Spraying` a `SprayDir`, podle nich kreslí oblak každý klient. Účinek počítá `FireService.ApplyAgentToPart` z `Config.Extinguisher`. Sražené ohnisko pevné látky má atribut `Glowing`; `FireService.IsBurning` ho počítá jako neuhašené.

### 3.4 Zásah vodou a termokamera (jen klient)
* `FireService` zapisuje na zasažený díl `WaterLpm` (l/min, 0 = voda nedopadá) a `WaterPattern`. `FireEffectsController` podle nich sráží plamen, mění jeho barvu a pouští páru `VodniPara`, kouř `KourHaseni` a kapky `OdrazVody`. Velikost plamene počítá klient z `Heat` a `Fuel` (`FireLook.FlameSize`), server ji nenastavuje.
* `AimCameraController` posune hotovou kameru ve 3. osobě o 2,8 studs doprava a 1,3 nahoru a stočí ji k místu 20 studs před hasičem, kam mířil původní střed obrazovky. Od zdí drží odstup 0,5 studs. Posun se před výchozí kamerou každý snímek vrací, jinak by se pohled sám stáčel. Míří se dál na střed obrazovky. V 1. osobě a s jinou věcí v ruce se nic neposouvá.
* `WaterAimController` ukazuje místo dopadu proudu nebo hasiva, u scénářů s autem i text: před otevřením ventilu, na co hasič míří, při stříkání jestli voda oheň zasahuje, nedosáhne, brání jí kapota nebo jde mimo. Zásah čte z `WaterLpm`, ve více hráčích ho proto může potvrdit i proud kolegy na stejné ohnisko.
* `ThermalScene` zrcadlí do `ViewportFrame` viditelné díly do 110 studs (nejvýš 1200, podle úhlové velikosti) a barví je podle teploty: odstíny šedi, od 150 °C žlutá, od 320 °C oranžová, od 430 °C červená. Díly bez teplotního atributu mají odhad z materiálu, blízkosti ohniska a horké vrstvy pod stropem. Kouř se nekreslí, sklo je neprůhledné.
* Bodový teploměr měří raycastem od hlavy hasiče do středu displeje. Nádrž LPG a trakční baterii pozná i těsně za plechem.

* `WaterJet` počítá dráhu plného proudu z tlaku a průtoku (výtoková rychlost, tíže, odpor vzduchu). Server po ní hledá překážku a zasažená ohniska, klient po ní kreslí `WaterJet` a částice. `HitDist` a `WaterBeamFeedback` u plného proudu znamenají délku dráhy, ne vzdušnou čáru.
* Zorník masky (`MaskGui`) má `DisplayOrder` -9: nad kouřem, pod všemi panely a hláškami.

### 3.5 `DriveService` + `DriveController` (příjezd s CAS)
* Stojící CAS má všechny díly ukotvené. Pro jízdu je `DriveService` přivaří k podvozku (`JizdniSvar`) a odkotví; po zařazení P vůz vyrovná, ukotví a svary odstraní. Ostatní moduly tak pracují s CAS stejně jako dřív.
* Síťovým vlastníkem vozu je řidič. `DriveController` mu každý krok nastaví rychlost podvozku podle jednoduchého modelu dvou náprav, tíži vyrovnává `VectorForce`. Bez řidiče je podvozek ukotvený.
* Atributy CAS: `Gear` (`"P"` \| `"D"`), `SirenOn`, `BeaconsOn`, `AlleyMode`.
* `SimulationState.CasStaged == false` znamená, že družstvo je na cestě (`Shared/Arrival`). Oheň, nádrž LPG a čas u úniku látky do té doby stojí.
* Přímé spuštění přes `SelectScenario` jízdu vynechá, CAS stojí na (-4, 0, 10). Používají ho testy.

### 3.6 `StagingService` (postavení a zajištění CAS)
* `PlaceCAS` postaví vůz na danou polohu při načtení scénáře. Hráči ho přemisťují jen jízdou.
* Po zařazení P zavolá `DriveService` `FinishStaging` (odstup a směr větru, `CasStaged = true`) a `IncidentService.CheckCas`. Špatné místo hra nezakáže, jen na něj upozorní a projeví se následky.
* Místo zásahu a nejmenší odstup vrací `Shared/Arrival` (`Target`, `MinDistance`) pro server i desku řidiče.
* Testy staví CAS bez jízdy příkazem `stage` v `tests/AutoTest.server.luau`.
