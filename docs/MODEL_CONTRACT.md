# Kontrakt 3D modelů, tagů a atributů (MODEL_CONTRACT)

Aby se už nikdy neopakovala situace z verze 1 (kdy skripty hádaly rozměry náhodných modelů z Roblox Toolboxu a vytvářely nefunkční neviditelné hitboxy), definuje tento dokument **závaznou smlouvu mezi 3D modely ve `Workspace` a skripty v `src/`**.

> [!TIP]
> **Okamžitá spustitelnost bez ručních modelů:**
> Pokud v `.rbxlx` některý model (nebo jeho dílčí socket) chybí, `ProceduralBuilder.luau` automaticky vygeneruje čistou, plně funkční a přesně označenou geometrii podle tohoto kontraktu. Vývojář tak může hru kdykoli spustit přes `rojo serve` i na prázdném místě. Pokud později nahradí CAS, hořící auto nebo garáž detailním modelem z Roblox Studia, stačí dodržet názvy, tagy a Attachmenty níže.

---

## 1. Požární automobil (`Workspace.CAS`)

* **Typ:** `Model` s nastaveným `PrimaryPart` (podvozek orientovaný tak, aby `-LookVector` směřoval dopředu a `+Z` dozadu k čerpadlu).
* **Atributy na modelu `CAS`:**
  * `TankCapacity` (`number`, výchozí `4000`)
  * `HandbrakeSet` (`boolean`, výchozí `false`)
  * `ChocksPlaced` (`boolean`, výchozí `false`)
  * `BeaconsOn` (`boolean`, výchozí `false`)
  * `AlleyMode` (`"Off" | "Left" | "Both" | "Right"`, výchozí `"Off"`): sváděcí rampa na zádi, strany platí při pohledu zezadu
  * `DamageHeat` (`number`, `0..100`)
* **Povinné podčásti / Sockety (tagované nebo pojmenované uvnitř `CAS`):**

| Název dílu / Attachmentu | CollectionService Tag | Účel |
| :--- | :--- | :--- |
| `PumpPanelPart` | `CAS_PumpPanel` | Trigger pro otevření ovládacího panelu čerpadla (`ProximityPrompt`, klávesa `F`). |
| `Outlet_B1` (s Attachmentem `SocketAttach`) | `WaterSocket` | Výtlak B1 čerpadla, na levém boku zádi. Atributy: `SocketId="CAS_B1"`, `SocketKind="B_Out"`, `ParentEquipmentId="CAS"`, `ValveOpen=false`, `ConnectedHoseId=""`, `HasNozzle=false`. |
| `Outlet_B2` (s Attachmentem `SocketAttach`) | `WaterSocket` | Záložní výtlak B2, na pravém boku zádi. Atributy: `SocketId="CAS_B2"`, `SocketKind="B_Out"`, `ParentEquipmentId="CAS"`, `ValveOpen=false`, `ConnectedHoseId=""`, `HasNozzle=false`. |
| `Intake_TankFill` (s Attachmentem `SocketAttach`) | `WaterSocket` | Plnicí hrdlo nádrže B z hydrantu. Atributy: `SocketId="CAS_FILL"`, `SocketKind="B_In"`, `ParentEquipmentId="CAS"`, `ValveOpen=false`, `ConnectedHoseId=""`, `HasNozzle=false`. |
| `Shutter_Hoses` | `CAS_Shutter` | Levá roleta: hadice B a C, rozdělovač, proudnice, hasicí přístroje. Atribut `Side="Left"`. |
| `Shutter_Tech` | `CAS_Shutter` | Pravá roleta: technické vybavení podle `EquipmentCatalog.luau`. Atribut `Side="Right"`. |
| `Locker_PPE` | `CAS_LockerPPE` | Výstrojní prostor pro oblečení OOP (zásahový oblek, helma, vesta) a nasazení IDP (SCBA), výzva `VystrojIDP` (P); výzva `VymenaLahve` (F) dá plnou tlakovou láhev. |
| `ZebrikStrecha`, `ZebrikZadSplh` | – | Výzva u žebříku na střeše (`RoofLadder` a `Pricka` zmizí, když je žebřík vzatý) a neviditelná šplhací část na zádi. |
| `NositkaStrecha` | `CAS_Stretcher` | Výzva u složených nosítek na střeše (`R`). Díly `NositkaSlozena` zmizí, když jsou nosítka venku. |
| `WheelChockSpot` | `CAS_ChockSpot` | Místo u kola pro založení klínů (`ProximityPrompt`, klávesa `U`). Texty a dobu podržení mění `ChocksPlaced`. |
| `ZakladaciKlin` | – | Klíny u levého zadního kola; ukážou se až při `ChocksPlaced=true`. |
| `KlinVDrzaku` | – | Tytéž klíny v držácích za kolem; vidět jsou, dokud `ChocksPlaced=false`. |
| lampy majáků / boční osvětlení | `CAS_Beacon` / `CAS_Alley` | Bliká a rozsvěcí je klient (`VehicleLightsController`) podle `BeaconsOn`, sváděcí rampu podle `AlleyMode`. |

* **Vzhled:** staví ho `CasBuilder.luau`. Vozidlo je dlouhé asi 21 studů, příď míří k `-Z` (z = −12), zadní stěna s čerpadlem zůstává na původním místě. Kolize řeší neviditelné obálky, detaily mají `CanCollide=false` a `CanQuery=false`.

---

## 2. Scénářová scéna a objekty (`Workspace.ActiveScenario`)

Každý spuštěný scénář je zabalen do jednoho kontejneru `Workspace.ActiveScenario`, což umožňuje čistý reset bez zbytků ve světě.

### 2.1 Společné prvky scény
* **Hydrant (`Model` s `BasePart` portem):**
  * Tag `WaterSocket` na výstupním dílu, atributy: `SocketId="HYDRANT_1"`, `SocketKind="B_Out"`, `ParentEquipmentId="Hydrant"`, `ValveOpen=false`, `ConnectedHoseId=""`, `HasNozzle=false`.
* **Vítr (`ActiveScenario` atributy):**
  * `WindDirection` (`Vector3`, jednotkový horizontální vektor směru větru)
  * `WindSpeed` (`number`, m/s, výchozí `3.0–8.0`)
* **Měřítko:** `Config.STUDS_PER_METER = 2.8` (postava 1,8 m, auto 4,6 m). Jedna hadice B i C má 20 m = 56 studs.
* **Provoz (`TrafficService`, `ReplicatedStorage.Traffic`):**
  * Každé auto je `Configuration` s atributy `Dir`, `X`, `Z`, `V`, `Braking`, `Horn`, `Skid`, `Model`; modely posouvá klient (`TrafficController`) z předloh v `ReplicatedStorage.TrafficCars`.
  * První auto vyjede tak, aby k místu zásahu dojelo `Config.Traffic.FIRST_CAR_SEC` po zaparkování CAS (`CasStaged`).
  * Jezdí se vpravo: pruh +X vede k -Z. U elektromobilu zabírá pravý pruh nabíjecí stání, jezdí jen protisměr.
  * Atributy složky: `Enabled` (vypne provoz), `ClosedPlus` / `ClosedMinus` (směr uzavřen).
* **Uzavření místa (`PerimeterService`):**
  * Kužely (`DeployedCone`) a sloupky pásky (`TapePost`) mají tag `SafetyPerimeter`; samotná páska je `DeployedTape`.
  * Směr je uzavřený, když před místem zásahu stojí v jeho polovině vozovky aspoň 2 kužely nebo sloupky (u úniku látky kdekoli před nebezpečnou zónou). Auto zastaví i před jediným kuželem, sloupkem nebo páskou ve svém pruhu. Počet kusů není omezený, kus se sebere klávesou F.

### 2.2 Hořící vozidlo (`ScenarioCar` – varianty `ICE`, `LPG`, `EV`)
* **Atributy na modelu:**
  * `DriveType`: `"ICE"` | `"LPG"` | `"EV"`
  * `EvPluggedIn`: (`boolean`, pouze u `EV` se nabíjecí kabel táhne k `ChargingPost`)
  * `EvChargerOn`: (`boolean`, pouze `EV`) stanice je pod napětím; vypíná ji `ChargerStop`
  * `EvHvDisabled`: (`boolean`)
  * `BatteryWatchSec`, `BatteryStable`: sledování baterie ochlazené pod 60 °C
  * `TankRuptured`: (`boolean`, pouze `LPG`)
  * `GasValveClosed`: (`boolean`, pouze u `LPG`) jde nastavit jen u nehořícího úniku
  * `GasBurnedOut`: (`boolean`, pouze u `LPG`) plyn kontrolovaně vyhořel
* **Kroky zásahu (`ChecklistService`, atributy modelu, `boolean`):** společné `CasDone`, `RoadDone`, `SurveyDone`, `WaterDone`, `CoverDone`, `MaskDone`, `FiresDone`, `AllDone`; benzin a LPG navíc `HoodDone`, LPG `TankDone` a `GasDone`, elektromobil `ChargerDone`, `HvDone` a `BatteryDone`. `WaterDone`, `CoverDone`, `MaskDone` a průzkum zůstanou splněné, ostatní platí jen po dobu, kdy stav trvá; po `AllDone` se už nic nehodnotí. Doplňují je `CasDistance` (m), `RoadClosed` a `RoadNeeded` (u elektromobilu 1, jinak 2), `SurveyLeft`, `SurveyRight`, `SurveySeen` (0 až 2), `FiresLeft` (bez plamene plynu LPG) a `TankSprayed`. Části trojité ochrany jsou `CoverVoda`, `CoverPrasek` a `CoverCO2`, stejné má i `ScenarioIncident`.
* **Každé auto má právě jeden pohon.** Benzin: motor, kabina, rozlité palivo. LPG: motor, kabina, nádrž (bez rozlitého benzinu). EV: kabina a baterie (bez motoru, masky, výfuku a paliva).
* **Otevíratelné / páčitelné překážky (Okluze!):**
  * Díly `Hood` (kapota), `Trunk` (kufr), `DriverDoor` s tagem `BreachablePart`:
    * Atributy: `IsOpen` (`boolean`), `RequiresTool` (`boolean`, např. deformovaná kapota vyžaduje `Halligan`), `SurfaceTemp` (`number`, °C – měřitelné termokamerou).
    * `Hood` má navíc `HingeZ` (`number`): místní Z závěsu, kolem kterého se kapota odklopí i s detaily.
* **Ohniska (`FireNode`, CollectionService tag `FireNode`):**
  * `EngineFire`: pod `Hood`, `FuelClass="Solid"`, `Heat=650`, `Fuel=100`, `BlockedBy="Hood"`.
  * `CabinFire`: uvnitř kabiny, `FuelClass="Solid"`, `Heat=550`, `Fuel=80`.
  * `SpillFire` (pouze `ICE`): neviditelný díl 8,5 × 6 studs na vozovce, z větší části vlevo vedle auta, `FuelClass="Liquid"`, `Heat=480`, `Fuel=75` (citlivé na vzkypění kompaktním proudem > 250 °C). Skvrnu benzinu kreslí model `LouzeBenzinu`, plameny po hladině klient (`PlamenLouze`). Plný proud louži zasáhne, jen když do ní dopadne, ne když nad ní přeletí (`WaterJet.HitsPool`).
  * `LpgTankFire` (pouze `LPG`): v kufru/podvozku, `FuelClass="GasLeak"`, `Leaking` (`boolean`). Stav nádrže nese `LpgMultivalve`: `SurfaceTemp`, `GasLeft` (0..100), `ReliefOpen`, `GasCloud` (0..1). Počítá ho `GasTankService`.
  * `EvBatteryFire` (pouze `EV`): v podvozku, `FuelClass="BatteryHV"`, `Heat=750`, `ThermalRunaway` (`boolean`), vyžaduje sražení pod `60 °C`.
* **Speciální interakční body:**
  * `LpgMultivalve`: tag `LpgValve`, `ProximityPrompt` (vyžaduje přístup s minimálním sáláním nebo pod vodní clonou).
  * `ChargerStop` / `ChargingPlug` / `HvDisconnect` (v tomto pořadí; `HvDisconnect` je pod kapotou): tag `EvSafetyPoint`, `ProximityPrompt`.
  * Body jsou zčásti zapuštěné v karoserii, jejich prompty proto mají `RequiresLineOfSight=false`.
* **Vzhled:** staví ho `CarBuilder.luau`; `CarBody` a `CarCabin` jsou neviditelné obálky pro kolize, zásah vodou a termokameru.

### 2.3 Garáž (`ScenarioGarage`)
* **Kompartment (`CompartmentZone`, neviditelný objemový `BasePart`):**
  * Tag `CompartmentZone`.
  * Atributy: `CeilingGasTemp` (`number`, °C), `SmokeDensity` (`number`, `0..1`), `BackdraftRisk` (`number`, `0..1`, počítá `GarageService`), `BackdraftHappened` (`boolean`), `IsVentilated` (`boolean`).
* **Kroky zásahu (`ChecklistService`, atributy modelu, `boolean`):** `CasDone`, `SurveyDone`, `WaterDone`, `VentDone`, `DoorDone`, `EntryDone`, `RescueDone`, `FiresDone`, `AirDone`, `AllDone`. Doplňují je `CasDistance` (m), `SurveyFront`, `SurveyBack`, `SurveySeen` (0 až 2), `VictimOut` a `FiresLeft`.
* **Otvory (přiváděcí / odváděcí):**
  * `MainDoor` (garážová vrata): tag `GarageDoor`, atributy `IsOpen` (`boolean`), `SurfaceTemp` (`number`), `OpeningRole="Intake"`.
    * Vnější senzor `DoorApproachZone` před vraty kontroluje, zda hráč při otevírání stojí bezpečně **mimo osu vrat** (`ML P.14`).
  * `BackWindow` / `SideExit` (odváděcí otvor): tag `VentOpening`, atributy `IsOpen` (`boolean`), `OpeningRole="Exhaust"`, `RequiresTool=true` (lze rozbít/otevřít Halliganem nebo zevnitř).
* **Vnitřní ohniska (`FireNode`):**
  * Hořící vůz/regál/pneumatiky uvnitř garáže + volitelná figurína `Victim` s tagem `RescueVictim` a tepelnou stopou `SurfaceTemp = 37` (viditelná v termokameře skrz kouř!).

---

### 2.4 Rodinný dům (`ScenarioHouse`)
Staví ho `HouseBuilder.luau`, pravidla řídí `HouseService.luau` a `LadderService.luau`. Místní osa +Z domu míří k silnici.

* **Kroky zásahu (atributy modelu, `boolean`):** `CasDone`, `SurveyDone`, `EnergyDone`, `LadderDone`, `WaterDone`, `EntryDone`, `RescueDone`, `FiresDone`, `AirDone`, `AllDone`. `CasDone`, `WaterDone` a `AirDone` počítá `ChecklistService`, ostatní `HouseService`. Lze je plnit v libovolném pořadí, chybný postup má následky a upozornění. Doplňují je `SurveySeen` (0 až 4), `CasDistance` (m), `Smoke` (`0..1`, zakouřenější podlaží) a `FiresLeft`.
* **Energie:** `PowerBox` a `GasBox` mají tag `HouseSafetyPoint` a atributy `PointKind` (`"Power"` | `"Gas"`), `Done`. Stav domu je v `PowerOn`, `GasOn` a `GasCloud` (`0..1`, nahromaděný plyn po sražení plamene při otevřeném HUP).
* **Obhlídka:** čtyři body s tagem `SurveyPoint`, atributy `Side` (`"A"` až `"D"`) a `Seen`.
* **Vchod:** `HouseDoor` s tagem `HouseDoor`, `IsOpen`, `OpeningRole="Intake"`, otevírá se Halliganem.
* **Okna:** tag `VentOpening` jako u garáže. Okna v patře mají navíc tag `LadderTarget` a atributy `AboveFire` (pod oknem šlehají plameny), `OutZ` (směr ven), `Ladder` (stojí u něj žebřík).
* **Žebřík:** nástroj `Zebrik` vytvoří pod oknem model `PlacedLadder` s patkou `LadderFoot` a neviditelnou šplhací částí `LadderTruss`.
* **Zakouření:** `ZoneGround` a `ZoneUpper` s tagem `CompartmentZone`, každé podlaží zvlášť.
* **Ohniska:** `KitchenGasFire` (`FuelClass="GasLeak"`, hoří, dokud je otevřený HUP), `KitchenFire`, `SofaFire`, `ChildRoomFire`. V patře leží `Victim`. V obou scénářích je `Victim` neviditelná obálka a vzhled tvoří model `Postava` z `VictimBuilder.luau` (atribut `Pose` = `Lying` / `Carried`).

### 2.4a Únik nebezpečné látky (`ScenarioIncident`)
Staví ho `IncidentBuilder.luau`, pravidla řídí `IncidentService.luau`, konstanty jsou v `Config.Incident`. `PrimaryPart` je neviditelný díl `AccidentPoint`, od kterého se měří odstup CAS i zóna.

* **Kroky (atributy modelu, `boolean`):** `DistanceDone`, `UpwindDone`, `RearDone`, `RoadDone`, `ZoneDone`, `CoverDone`, `MaskDone`, `RescueDone`, `DriverDone`, `AroundDone`, `WindDone`, `DeconDone`, `AllDone`. Prvních pět platí jen po dobu, kdy stav trvá. Doplňují je `CasDistance` (m), `RoadClosed` (0 až 2), `ZonePercent` (0 až 100), `AroundCount` (0 až 3), `WindShifted`, `DeconBuilt`, `DeconLeft` (kolik hasičů čeká na oplach), `UnitComing` a `UnitHere`.
* **Zóna:** `DeployedTape` má atributy `From` a `To` (`Vector3`). Uzavření obvodu počítá `Cordon.luau`.
* **Řidič:** `Victim` s atributy `DangerCenter` a `DangerRadius`. Za tímto poloměrem dostane `OutOfDanger`, předání viz 2.4b.
* **Náklad:** jeden IBC kontejner stojí na valníku, druhý leží za ním a vytéká z něj látka (díly `Ibc…`, `Vytok`, `Louze`). Je to jen vzhled, bez měření a účinků.
* **Ovládané díly:** `HomeDoor`, `Battery`, `Drain`, `WindPole`. Rukáv `Rukav` se natáčí podle `ActiveScenario.WindDirection`.
* **Dekontaminace:** nástroj `Dekontaminace` postaví `DeconStation` (`DeconBuilder.luau`) 15 až 23 m od místa úniku na návětrné straně. Kdo vstoupil do zóny, opláchne se na díle `Vana`.
* **Předurčená jednotka:** model `SpecialUnit` (`UnitTruckBuilder.luau`, vzhled z `CasBuilder.luau`) přijede po silnici a zastaví za první CAS.

### 2.4c Požár trafostanice (`ScenarioTrafo`)
Staví ho `TrafoBuilder.luau`, pravidla řídí `TransformerService.luau`, konstanty jsou v `Config.Trafo`. Vzdálenost od spadlého vodiče počítá `TrafoLine.luau` z dílů `VodicNaZemi`. `PrimaryPart` `AccidentPoint` je zhruba uprostřed ležícího vodiče.

* **Kroky (atributy modelu, `boolean`):** `CasDone`, `RoadDone`, `SurveyDone`, `ZoneDone`, `UtilityHere`, `CoverDone`, `OffDone`, `MaskDone`, `FiresDone`, `AllDone`. Doplňují je `PowerOn` (vedení je pod napětím), `UtilityCalled`, `SwitchSec` (zbývající sekundy vypínání), `CasDistance` (m), `CasFar`, `RoadClosed`, `SurveySeen`, `ZonePercent` a `FiresLeft`. `ZoneDone` po vypnutí vedení zůstane splněný, `FiresDone` platí jen po vypnutí.
* **Přivolání provozovatele:** velitel vysílačkou, složka `Electric`. Příjezd řídí scénář přes `RadioService.SetHandler` a `TransformerService.CallUtility`. Ostatním složkám určuje místo atributy `Spot_<Id>`.
* **Ohniska:** `TrafoFire` a `OlejFire` (`FuelClass="Liquid"`), `TravaFire` (`"Solid"`).
* **Vůz provozovatele:** `UtilityVan` z `VanBuilder.luau`, výzva `Provozovatel` je na jeho `PrimaryPart`.

### 2.4b Předání osoby záchranné službě
* Ve scénářích s osobou (garáž, dům, únik látky) přijede po přivolání vysílačkou do `ActiveScenario` model `Ambulance` z `VanBuilder.luau`. Kde zaparkuje, určuje atribut složky `ActiveScenario` `Spot_Ambulance` (`CFrame`, záď směrem +Z). Stejně jde určit místo i pro jinou složku (`Spot_<Id>`), jinak si vůz najde volné na krajnici u CAS. Za zádí má díl `Nositka` s tagem `AmbulanceBed` a promptem.
* Osobu nese `GarageService`. Atribut `OutOfDanger` dostane po vynesení z nebezpečí, `Rescued` až po uložení na nosítka. Cestou ji hasič neodkládá, leží na zemi jen tehdy, když je sám vyřazený.
* Rozložená nosítka `ZdravotnickaNositka` (tag `Stretcher`) staví `StretcherBuilder.luau` do `ActiveScenario`. Osa `-Z` míří k hlavě. Díly `KonecHlava` a `KonecNohy` nesou výzvy k uchopení. Atributy: `HeadBy` a `FootBy` (UserId nosiče, 0 = nikdo), `Active` (poloha se mění), `PoseBody`, `PoseHead`, `PoseFoot` (cílové polohy ze serveru, klient je vyhlazuje).

### 2.5 Výstroj hasiče (`Vystroj` v postavě hráče)
* Staví ji `FirefighterOutfit.luau`. Osobní vzhled z Robloxu se nenačítá (`StarterPlayer.LoadCharacterAppearance=false`), jméno hráče je na přilbě.
* Atributy hráče: `HasSCBA` (IDP na zádech), `ScbaMaskOn` (maska nasazená, dýchá z přístroje).
* Atribut modelu `StavIDP`: `"Bez"` | `"NaZadech"` | `"Pouziva"`. Vzduch ubývá a IDP chrání před kouřem pouze ve stavu `"Pouziva"`.

---

## 3. Připojovací uzly vodní sítě a nástroje

### 3.1 `WaterSocket` (jednotný protokol připojení)
Jakýkoli port, ke kterému lze připojit hadici B, hadici C nebo proudnici, musí mít tag `WaterSocket` a tyto atributy:

| Atribut | Typ | Popis |
| :--- | :--- | :--- |
| `SocketId` | `string` | Unikátní ID uzlu v grafu (`"CAS_B1"`, `"DIST_IN"`, `"DIST_L"`, `"HOSE_END_3"`...). |
| `SocketKind` | `string` | `"B_Out"` \| `"B_In"` \| `"C_Out"` \| `"C_In"` |
| `ParentEquipmentId` | `string` | ID nadřazeného zařízení (`"CAS"`, `"Distributor_1"`, `"Hose_4"`). |
| `ValveOpen` | `boolean` | Stav uzavíracího kohoutu na tomto výtoku (pro rozdělovač a hydrant). |
| `ConnectedHoseId` | `string` | ID připojené hadice nebo `""`, pokud je port volný. |
| `HasNozzle` | `boolean` | `true`, pokud je na konec připojena proudnice. |

**Hadice (`HoseService`):** vedení má `Sections` spojených hadic po 20 m (nejvýš 5) a `Joints` s polohou spojek. Volný konec na zemi je `HOSE_END_n`: s hadicí stejného typu v ruce se připojí další, bez ní se konec zvedne, na konec C se nasadí proudnice. Když hasič s hadicí padne nebo odejde ze hry, konec zůstane ležet a jde použít.

**Rozdělovač (`DistributorBuilder`):** hliníkový odlitek B-CBC, vstup `_IN` na +Z, výstupy `_L`, `_M`, `_R` na -Z. Páka podél výstupu = otevřeno, napříč = zavřeno.

**Kusy vybavení:** každý kus je buď v CAS (`CasStock`), u hasiče (`Tool`), na zemi (model `DroppedEquipment` s atributem `Item`), nebo použitý ve scéně. Rozvinutá hadice nástroj spotřebuje, smotáním (`RollUp`) se vrátí tolik kusů, kolik mělo vedení `Sections`. Rozdělovač bez hadic a vypnutý ventilátor jde zvednout výzvou `Zvednout` (F). Vybavení padlého hasiče zůstane na zemi, nový scénář sklad doplní.

### 3.2 Nástroje (`Tool` generované přes `EquipmentService`)
Všechny nástroje se vytvářejí programově (nebo klonováním z předlohy se standardním `Handle` orientovaným dopředu `-Z`, s `Attachment`em `TipAttachment` na ústí proudnice):
* `HadiceB` (hadice B75)
* `HadiceC` (hadice C52)
* `Rozdelovac` (přenosný rozdělovač B -> C/B/C; po položení na zem vytvoří model `PlacedDistributor` se 4 `WaterSocket` porty: `DIST_IN` (`B_In`), `DIST_L` (`C_Out`), `DIST_M` (`B_Out`), `DIST_R` (`C_Out`))
* `Proudnice` (kombinovaná proudnice C52 s `TipAttachment`):
  * **Individuální atributy na každé instanci `Proudnice`** (aby mohly současně fungovat 2 nezávislé proudy C1 a C2):
    * `AttachedSocketId` (`string`, ID koncovky hadice C, na kterou je proudnice napojena, nebo `""`)
    * `NozzleOpen` (`boolean`, stav pákového ventilu)
    * `FlowSetting` (`number`, `50 | 100 | 150 | 200 | 250` l/min)
    * `Pattern` (`string`, `"Compact" | "Fog" | "Shield"`)
    * `EffectivePressure` (`number`, bar – počítá server pro danou větev)
    * `EffectiveFlow` (`number`, l/min – počítá server pro danou větev)
    * `RecoilForce` (`number`, N – počítá server)
    * `BracedByUserId` (`number`, `0` pokud nikdo nejistí, jinak `UserId` hasiče H2/H4 stojícího za střelcem)
* `Prechod` (přechod B-C na konec hadice B nebo na výstup B; spojka pak má `SocketKind="C_Out"`, `Adapter=true` a u konce hadice `NextHoseId` = hadice C vedoucí dál; neomezený počet, spojka C míří k `-Z`)
* `Termokamera` (ruční TIC)
* `Halligan` (ruční páčidlo pro otevírání kapoty, oken, vrat)
* `Kuzel` (výstražný kužel; kliknutím na zem se položí další kus)
* `Paska` (kliknutí postaví sloupek, další se s ním spojí páskou, na delší vzdálenost se sloupky po 24 studs doplní samy; schováním pásky se úsek ukončí)
* `Zebrik` (nastavovací žebřík, bere se na střeše CAS; kliknutím k domu se ustaví pod nejbližší okno v patře)
* `Dekontaminace` (improvizované dekontaminační stanoviště, jen ve scénáři úniku látky; další kliknutí ho přesune)
* `Ucpavka` (rychloucpávka kanálové vpusti, jen ve scénáři úniku látky)
* `PPV` (přenosný přetlakový ventilátor; po položení na zem model `PlacedPPV` s atributem `FanRunning: boolean` a směrovým kuželem)

---

## 4. Zvuky (`SoundController`)
Všechna čísla zvuků jsou v tabulce `IDS` na začátku souboru; výměna zvuku znamená změnit jedno číslo. Smyčky (oheň, voda, čerpadlo, dýchání, píšťalka, ventilátor, únik plynu, auta) se řídí atributy ve scéně, jednorázové zvuky změnou atributu.
