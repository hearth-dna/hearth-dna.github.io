import Foundation

/// A port of `frontend/src/health/presets.ts`: common situations offered as one-tap starting
/// points for an entry. A preset only prefills the form (kind, title, body part, tags, unit); the
/// title it writes is the English one, as on the web, and the chip shows `preset.<id>`.
struct HealthPreset: Identifiable, Equatable {
    let id: String
    let title: String
    let kind: HealthKind
    var bodyPart: String?
    var tags: [String]?
    /// Measurements only.
    var unit: String?
    /// Measurements with two numbers (systolic/diastolic): the `preset.pair.*` label of each.
    var pair: [String]?
    /// Ratings from 1 to 10 of how something was (sleep, mood): what 1 and 10 mean, as `scale.<word>`.
    var scale: [String]?
    /// Other names for the same thing, as people type them or documents say them (English, Russian,
    /// Ukrainian, German, Spanish, French). The name in the UI language is `preset.<id>`.
    var synonyms: [String] = []
    /// Illnesses: the id of the wider one this refines ("Flu" of "Cold or flu"), nil for the widest.
    var broader: String?
    /// Dental: which teeth, on the tooth chart (stored in `details`, Teeth.swift).
    var teeth = false
    /// The tooth chart opens on the milk teeth (teething).
    var milkFirst = false
}

enum HealthPresets {
    static let measurements: [HealthPreset] = [
        measurement("temperature", "Body temperature", "°C", bodyPart: "armpit", synonyms: ["temperature", "temp", "body temp", "температура", "t°"]),
        measurement("blood-pressure", "Blood pressure", "mmHg", pair: ("systolic", "diastolic"), bodyPart: "heart", synonyms: ["bp", "давление", "артериальное давление"]),
        measurement("heart-rate", "Heart rate", "bpm", bodyPart: "heart", synonyms: ["pulse", "hr", "resting heart rate", "пульс", "чсс"]),
        measurement("spo2", "Blood oxygen (SpO₂)", "%", bodyPart: "lungs", synonyms: ["spo2", "oxygen saturation", "blood oxygen", "сатурация"]),
        measurement("weight", "Weight", "kg", synonyms: ["body mass", "body weight", "mass", "вес", "масса тела", "масса"]),
        measurement("height", "Height", "cm", synonyms: ["body height", "length", "stature", "рост", "длина тела"]),
        measurement("glucose", "Blood glucose", "mmol/L", synonyms: ["glucose", "blood sugar", "sugar", "сахар", "глюкоза", "сахар крови"]),
        measurement("sleep", "Sleep", "h", synonyms: ["sleep duration", "time asleep", "сон"]),
        measurement("peak-flow", "Peak flow", "L/min", bodyPart: "lungs"),
        measurement("respiratory-rate", "Breathing rate", "breaths/min", bodyPart: "lungs"),
        measurement("waist", "Waist circumference", "cm", bodyPart: "abdomen", synonyms: ["waist", "талия", "обхват талии"]),
        measurement("hip", "Hip circumference", "cm", bodyPart: "hips", synonyms: ["hips", "hip", "бедра", "обхват бедер"]),
        measurement("body-fat", "Body fat", "%", synonyms: ["body fat percentage", "fat", "жир", "процент жира"]),
        measurement("muscle-mass", "Muscle mass", "%"),
        measurement("head-circumference", "Head circumference", "cm", bodyPart: "head", synonyms: ["head", "окружность головы"]),
        measurement("steps", "Steps", "steps", synonyms: ["step count", "шаги"]),
        measurement("water", "Water drunk", "L", synonyms: ["water", "dietary water", "вода"]),
        measurement("mood", "Mood", "/10", scale: ["bad", "good"], synonyms: ["настроение"]),
        measurement("stress", "Stress", "/10", scale: ["low", "high"], synonyms: ["стресс"]),
        measurement("sleep-quality", "Sleep quality", "/10", scale: ["bad", "good"], synonyms: ["quality of sleep", "качество сна", "якість сну", "schlafqualität", "calidad del sueño", "qualité du sommeil"]),
        measurement("energy", "Energy", "/10", scale: ["low", "high"], synonyms: ["energy level", "энергия", "бодрость", "енергія", "energie", "energía", "énergie"]),
        measurement("inr", "INR (blood clotting)", "ratio"),
    ]

    static let symptoms: [HealthPreset] = [
        symptom("headache", "Headache", "head", synonyms: ["head ache", "head pain", "головная боль", "болит голова", "головний біль", "болить голова", "kopfschmerzen", "kopfweh", "dolor de cabeza", "cefalea", "mal de tête", "maux de tête", "céphalée"]),
        symptom("migraine", "Migraine", "head", tags: ["migraine"], synonyms: ["мигрень", "мігрень", "migräne", "migraña", "jaqueca"]),
        symptom("fever", "Fever", "whole body", synonyms: ["high temperature", "pyrexia", "жар", "лихорадка", "повышенная температура", "гарячка", "підвищена температура", "fieber", "fiebre", "fièvre"]),
        symptom("chills", "Chills", "whole body", synonyms: ["shivering", "rigors", "озноб", "знобить", "schüttelfrost", "frösteln", "escalofríos", "frissons"]),
        symptom("fatigue", "Fatigue", "whole body", synonyms: ["tiredness", "tired", "exhaustion", "усталость", "утомляемость", "слабость", "втома", "слабкість", "müdigkeit", "erschöpfung", "cansancio", "agotamiento", "fatiga", "épuisement"]),
        symptom("dizziness", "Dizziness", "head", synonyms: ["dizzy", "vertigo", "lightheadedness", "головокружение", "кружится голова", "запаморочення", "schwindel", "mareo", "mareos", "vértigo", "vertiges", "étourdissements"]),
        symptom("nosebleed", "Nosebleed", "nose", synonyms: ["nose bleed", "epistaxis", "носовое кровотечение", "кровь из носа", "носова кровотеча", "nasenbluten", "sangrado nasal", "hemorragia nasal", "saignement de nez", "épistaxis"]),
        symptom("runny-nose", "Runny or blocked nose", "nose", synonyms: ["runny nose", "blocked nose", "stuffy nose", "congestion", "насморк", "заложенность носа", "нежить", "закладеність носа", "schnupfen", "verstopfte nase", "secreción nasal", "congestión nasal", "nez qui coule", "nez bouché", "rhume"]),
        symptom("sneezing", "Sneezing", "nose", tags: ["allergy"], synonyms: ["sneeze", "чихание", "чхання", "niesen", "estornudos", "éternuements"]),
        symptom("loss-of-smell", "Loss of smell or taste", "nose", synonyms: ["loss of smell", "loss of taste", "anosmia", "потеря обоняния", "потеря вкуса", "не чувствую запахов", "втрата нюху", "втрата смаку", "geruchsverlust", "geschmacksverlust", "pérdida del olfato", "pérdida del gusto", "perte de l'odorat", "perte du goût"]),
        symptom("sore-throat", "Sore throat", "throat", synonyms: ["throat pain", "боль в горле", "болит горло", "біль у горлі", "болить горло", "halsschmerzen", "dolor de garganta", "mal de gorge"]),
        symptom("hoarse-voice", "Hoarse voice", "throat", synonyms: ["hoarseness", "lost voice", "осиплость", "хрипота", "сел голос", "захриплість", "охриплість", "heiserkeit", "ronquera", "afonía", "enrouement", "voix enrouée"]),
        symptom("cough", "Cough", "lungs", synonyms: ["coughing", "кашель", "husten", "tos", "toux"]),
        symptom("phlegm", "Phlegm or sputum", "lungs", synonyms: ["sputum", "mucus in the chest", "мокрота", "мокротиння", "auswurf", "schleim", "flema", "esputo", "crachats", "glaires"]),
        symptom("wheezing", "Wheezing", "lungs", synonyms: ["wheeze", "whistling breath", "свистящее дыхание", "хрипы в груди", "свистяче дихання", "хрипи", "giemen", "pfeifende atmung", "sibilancias", "pitos", "respiration sifflante", "sifflements"]),
        symptom("shortness-of-breath", "Shortness of breath", "lungs", synonyms: ["breathlessness", "dyspnoea", "dyspnea", "одышка", "нехватка воздуха", "задишка", "atemnot", "kurzatmigkeit", "falta de aire", "disnea", "essoufflement", "dyspnée"]),
        symptom("chest-pain", "Chest pain", "chest", synonyms: ["боль в груди", "боль в грудной клетке", "біль у грудях", "brustschmerzen", "dolor de pecho", "dolor torácico", "douleur thoracique", "douleur à la poitrine"]),
        symptom("palpitations", "Palpitations", "heart", synonyms: ["racing heart", "heart pounding", "сердцебиение", "серцебиття", "herzklopfen", "herzrasen", "palpitaciones"]),
        symptom("nausea", "Nausea", "stomach", synonyms: ["feeling sick", "queasy", "тошнота", "подташнивает", "нудота", "übelkeit", "náuseas", "nausée", "nausées"]),
        symptom("vomiting", "Vomiting", "stomach", synonyms: ["being sick", "throwing up", "рвота", "блювання", "erbrechen", "vómitos", "vomissements"]),
        symptom("stool", "Stool", "abdomen", synonyms: ["bowel movement", "poo", "faeces", "stuhl", "stuhlgang", "стул", "кал", "випорожнення", "deposición", "heces", "selles"]),
        symptom("diarrhea", "Diarrhea", "abdomen", synonyms: ["diarrhoea", "loose stools", "диарея", "понос", "діарея", "пронос", "durchfall", "diarrea", "diarrhée"]),
        symptom("constipation", "Constipation", "abdomen", synonyms: ["запор", "закреп", "verstopfung", "estreñimiento"]),
        symptom("bloating", "Bloating", "abdomen", synonyms: ["bloated", "вздутие", "вздутие живота", "здуття", "здуття живота", "blähbauch", "hinchazón abdominal", "ballonnements"]),
        symptom("gas", "Wind or gas", "abdomen", synonyms: ["wind", "gas", "flatulence", "farting", "газы", "метеоризм", "гази", "blähungen", "flatulenz", "gases", "flatulencia", "flatulences", "gaz"]),
        symptom("stomach-ache", "Stomach ache", "stomach", synonyms: ["stomachache", "abdominal pain", "tummy ache", "боль в животе", "болит живот", "біль у животі", "болить живіт", "bauchschmerzen", "magenschmerzen", "dolor de estómago", "dolor abdominal", "mal de ventre", "mal à l'estomac", "douleur abdominale"]),
        symptom("loss-of-appetite", "Loss of appetite", "stomach", synonyms: ["no appetite", "poor appetite", "потеря аппетита", "нет аппетита", "втрата апетиту", "appetitlosigkeit", "pérdida de apetito", "falta de apetito", "perte d'appétit", "manque d’appétit"]),
        symptom("heartburn", "Heartburn", "chest", synonyms: ["acid reflux", "reflux", "изжога", "печія", "sodbrennen", "acidez", "ardor de estómago", "brûlures d'estomac", "pyrosis"]),
        symptom("urination", "Urination problems", "abdomen", synonyms: ["frequent urination", "peeing often", "polyuria", "частое мочеиспускание", "часто в туалет", "часте сечовипускання", "häufiges wasserlassen", "harndrang", "orinar con frecuencia", "micción frecuente", "envies fréquentes d’uriner", "pollakiurie"]),
        symptom("thirst", "Excessive thirst", "whole body", synonyms: ["thirst", "very thirsty", "polydipsia", "жажда", "сильная жажда", "спрага", "durst", "starker durst", "sed", "sed excesiva", "soif", "soif intense"]),
        symptom("dry-mouth", "Dry mouth", "mouth", synonyms: ["mouth dryness", "xerostomia", "сухость во рту", "сухість у роті", "mundtrockenheit", "trockener mund", "boca seca", "sequedad de boca", "bouche sèche", "sécheresse buccale"]),
        symptom("back-pain", "Back pain", "back", synonyms: ["backache", "боль в спине", "болит спина", "біль у спині", "болить спина", "rückenschmerzen", "dolor de espalda", "mal de dos"]),
        symptom("joint-pain", "Joint pain", "joints", synonyms: ["arthralgia", "aching joints", "боль в суставах", "болят суставы", "біль у суглобах", "gelenkschmerzen", "dolor articular", "dolor de articulaciones", "douleurs articulaires"]),
        symptom("muscle-pain", "Muscle pain", "muscles", synonyms: ["myalgia", "aching muscles", "боль в мышцах", "мышечная боль", "біль у м’язах", "muskelschmerzen", "dolor muscular", "douleurs musculaires"]),
        symptom("leg-cramps", "Leg cramps", "legs", synonyms: ["cramp in the leg", "calf cramp", "судороги в ногах", "сводит ногу", "судоми в ногах", "wadenkrampf", "beinkrämpfe", "calambres en las piernas", "calambre en la pierna", "crampes aux jambes", "crampe au mollet"]),
        symptom("rash", "Rash", "skin", synonyms: ["skin rash", "сыпь", "высыпания", "висип", "ausschlag", "hautausschlag", "sarpullido", "erupción", "éruption cutanée", "boutons"]),
        symptom("hives", "Hives", "skin", tags: ["allergy"], synonyms: ["urticaria", "nettle rash", "крапивница", "кропив'янка", "nesselsucht", "urtikaria", "urticaria aguda", "ronchas", "urticaire"]),
        symptom("itching", "Itching", "skin", synonyms: ["itch", "itchy skin", "зуд", "чешется", "свербіж", "juckreiz", "picor", "comezón", "démangeaisons", "prurit"]),
        symptom("bruising", "Bruising", "skin", synonyms: ["bruise", "bruises", "синяки", "синяк", "кровоподтёк", "синці", "blaue flecken", "bluterguss", "moratones", "hematomas", "bleus", "ecchymoses"]),
        symptom("cold-sore", "Cold sore", "mouth", synonyms: ["fever blister", "herpes labialis", "герпес на губах", "простуда на губе", "герпес на губі", "lippenherpes", "fieberbläschen", "herpes labial", "calentura", "bouton de fièvre", "herpès labial"]),
        symptom("hair-loss", "Hair loss", "head", synonyms: ["thinning hair", "alopecia", "выпадение волос", "облысение", "випадіння волосся", "haarausfall", "caída del cabello", "chute de cheveux", "perte de cheveux"]),
        symptom("eye-irritation", "Red or irritated eyes", "eyes", synonyms: ["eye irritation", "red eyes", "itchy eyes", "sore eyes", "раздражение глаз", "красные глаза", "подразнення очей", "augenreizung", "rote augen", "irritación ocular", "ojos rojos", "irritation des yeux", "yeux rouges"]),
        symptom("watery-eyes", "Watery eyes", "eyes", synonyms: ["teary eyes", "tearing", "слезотечение", "слезятся глаза", "сльозотеча", "сльозяться очі", "tränende augen", "ojos llorosos", "lagrimeo", "yeux larmoyants", "larmoiement"]),
        symptom("earache", "Earache", "ears", synonyms: ["ear pain", "боль в ухе", "болит ухо", "біль у вусі", "ohrenschmerzen", "dolor de oído", "mal d'oreille", "douleur à l'oreille"]),
        symptom("blocked-ears", "Blocked ears", "ears", synonyms: ["ear fullness", "plugged ears", "заложенность ушей", "заложило уши", "закладеність вух", "verstopfte ohren", "druck auf den ohren", "oídos tapados", "taponamiento de oídos", "oreilles bouchées"]),
        symptom("toothache", "Toothache", "mouth", tags: ["dental"], synonyms: ["tooth pain", "зубная боль", "болит зуб", "зубний біль", "zahnschmerzen", "dolor de muelas", "dolor de dientes", "mal de dents", "rage de dents"]).dental(),
        symptom("tooth-sensitivity", "Sensitive teeth", "mouth", tags: ["dental"], synonyms: ["sensitive tooth", "tooth sensitivity", "чувствительность зубов", "чувствительные зубы", "чутливість зубів", "empfindliche zähne", "schmerzempfindliche zähne", "sensibilidad dental", "dientes sensibles", "sensibilité dentaire", "dents sensibles"]).dental(),
        symptom("bleeding-gums", "Bleeding gums", "mouth", tags: ["dental"], synonyms: ["gum bleeding", "кровоточивость десен", "кровоточат десны", "кровоточивість ясен", "zahnfleischbluten", "sangrado de encías", "encías sangrantes", "saignement des gencives", "gencives qui saignent"]).dental(),
        symptom("swollen-gums", "Swollen gums", "mouth", tags: ["dental"], synonyms: ["gum swelling", "sore gums", "отек десны", "опухла десна", "набряк ясен", "zahnfleischschwellung", "geschwollenes zahnfleisch", "encías inflamadas", "gencives gonflées"]).dental(),
        symptom("loose-tooth", "Loose tooth", "mouth", tags: ["dental"], synonyms: ["wobbly tooth", "шатается зуб", "шатающийся зуб", "хитається зуб", "wackelzahn", "lockerer zahn", "diente flojo", "dent qui bouge"]).dental(),
        symptom("broken-tooth", "Chipped or broken tooth", "mouth", tags: ["dental"], synonyms: ["chipped tooth", "broken tooth", "cracked tooth", "скол зуба", "сломался зуб", "відколовся зуб", "abgebrochener zahn", "diente roto", "diente astillado", "dent cassée", "dent ébréchée"]).dental(),
        symptom("tooth-came-out", "Tooth came out", "mouth", tags: ["dental"], synonyms: ["lost a tooth", "tooth fell out", "lost tooth", "выпал зуб", "випав зуб", "zahn ausgefallen", "se cayó un diente", "dent tombée"]).dental(),
        symptom("teething", "Teething", "mouth", tags: ["dental"], synonyms: ["cutting teeth", "прорезывание зубов", "режутся зубы", "прорізування зубів", "zahnen", "dentición", "poussée dentaire"]).dental(milkFirst: true),
        symptom("insomnia", "Trouble sleeping", "", synonyms: ["insomnia", "sleeplessness", "can't sleep", "бессонница", "плохой сон", "безсоння", "schlaflosigkeit", "schlafstörungen", "insomnio", "insomnie"]),
        symptom("anxiety", "Anxiety", "", synonyms: ["anxious", "nervousness", "тревога", "тревожность", "тривога", "тривожність", "angst", "ängstlichkeit", "ansiedad", "anxiété"]),
        symptom("low-mood", "Low mood", "", synonyms: ["feeling down", "sadness", "плохое настроение", "подавленность", "пригнічений настрій", "niedergeschlagenheit", "gedrückte stimmung", "bajo estado de ánimo", "tristeza", "humeur triste", "déprime"]),
        symptom("period-pain", "Period pain", "abdomen", synonyms: ["menstrual pain", "menstrual cramps", "dysmenorrhoea", "dysmenorrhea", "болезненные месячные", "менструальная боль", "менструальний біль", "regelschmerzen", "menstruationsschmerzen", "dolor menstrual", "cólicos menstruales", "règles douloureuses", "douleurs menstruelles"]),
        symptom("night-sweats", "Night sweats", "whole body", synonyms: ["sweating at night", "ночная потливость", "потею ночью", "нічна пітливість", "nachtschweiß", "sudores nocturnos", "sueurs nocturnes"]),
        symptom("hot-flushes", "Hot flushes", "whole body", synonyms: ["flushing", "hot flushes", "hot flashes", "redness of the face", "приливы", "покраснение лица", "припливи", "почервоніння обличчя", "hitzewallungen", "gesichtsrötung", "sofocos", "rubor", "bouffées de chaleur", "rougeur du visage"]),
        symptom("swelling", "Swelling", "", synonyms: ["oedema", "edema", "swollen", "отёк", "отек", "отёки", "набряк", "schwellung", "ödem", "hinchazón", "gonflement", "œdème"]),
        symptom("numbness", "Numbness or tingling", "", synonyms: ["numbness", "tingling", "pins and needles", "онемение", "покалывание", "оніміння", "поколювання", "taubheit", "kribbeln", "entumecimiento", "hormigueo", "engourdissement", "picotements", "fourmillements"]),
        symptom("blurred-vision", "Blurred vision", "eyes", synonyms: ["blurry vision", "нечёткое зрение", "размытое зрение", "затуманене зору", "нечіткий зір", "verschwommenes sehen", "sehstörung", "visión borrosa", "vision floue"]),
        symptom("cold-intolerance", "Always feeling cold", "whole body", synonyms: ["cold intolerance", "feeling cold", "зябкость", "постоянно мёрзну", "мерзлякуватість", "kälteempfindlichkeit", "frieren", "intolerancia al frío", "frilosité", "intolérance au froid"]),
        symptom("confusion", "Confusion", "head", synonyms: ["disorientation", "спутанность сознания", "дезориентация", "сплутаність свідомості", "verwirrtheit", "desorientación", "confusión", "désorientation"]),
        symptom("difficulty-swallowing", "Difficulty swallowing", "throat", synonyms: ["trouble swallowing", "dysphagia", "трудно глотать", "затруднённое глотание", "дисфагия", "важко ковтати", "дисфагія", "schluckbeschwerden", "dysphagie", "dificultad para tragar", "disfagia", "difficulté à avaler"]),
        symptom("memory-loss", "Forgetfulness", "head", synonyms: ["memory loss", "memory problems", "забывчивость", "проблемы с памятью", "ухудшение памяти", "забудькуватість", "проблеми з пам’яттю", "vergesslichkeit", "gedächtnisprobleme", "olvidos", "pérdida de memoria", "oublis", "troubles de la mémoire", "perte de mémoire"]),
        symptom("mole-change", "New or changing mole", "skin", synonyms: ["changing mole", "new mole", "изменение родинки", "новая родинка", "зміна родимки", "нова родимка", "muttermal verändert", "neues muttermal", "lunar que cambia", "lunar nuevo", "grain de beauté qui change", "nouveau grain de beauté"]),
        symptom("stiffness", "Stiffness", "joints", synonyms: ["morning stiffness", "stiff joints", "скованность", "утренняя скованность", "скутість", "steifheit", "morgensteifigkeit", "rigidez", "raideur", "raideur matinale"]),
        symptom("cramps", "Muscle cramps", "muscles", synonyms: ["muscle spasms", "судороги", "спазмы мышц", "судоми", "muskelkrämpfe", "wadenkrämpfe", "calambres", "calambres musculares", "crampes", "crampes musculaires"]),
        symptom("tinnitus", "Ringing in the ears", "ears", synonyms: ["tinnitus", "buzzing in the ears", "шум в ушах", "звон в ушах", "шум у вухах", "дзвін у вухах", "ohrensausen", "ohrgeräusche", "zumbido de oídos", "acúfenos", "bourdonnements d'oreille", "acouphènes"]),
    ]

    /// Treatments and checkups done to the person: what happened, not how they felt.
    static let procedures: [HealthPreset] = [
        procedure("teeth-cleaning", "Teeth cleaning", bodyPart: "mouth", tags: ["dental"], synonyms: ["tooth cleaning", "dental cleaning", "scale and polish", "dental hygiene", "чистка зубов", "профессиональная чистка зубов", "чистка зубів", "професійна чистка зубів", "zahnreinigung", "professionelle zahnreinigung", "limpieza dental", "limpieza bucal", "détartrage", "nettoyage dentaire"]),
        procedure("dental-checkup", "Dental checkup", bodyPart: "mouth", tags: ["dental"], synonyms: ["dentist visit", "dental exam", "осмотр у стоматолога", "визит к стоматологу", "огляд у стоматолога", "zahnkontrolle", "kontrolle beim zahnarzt", "revisión dental", "chequeo dental", "contrôle dentaire", "visite chez le dentiste"]),
        procedure("dental-filling", "Dental filling", bodyPart: "mouth", tags: ["dental"], synonyms: ["filling", "tooth filling", "пломба", "пломбирование зуба", "пломбування зуба", "zahnfüllung", "füllung", "empaste", "obturación", "plombage", "obturation dentaire"]).dental(),
        procedure("tooth-extraction", "Tooth extraction", bodyPart: "mouth", tags: ["dental"], synonyms: ["extraction", "tooth removal", "удаление зуба", "видалення зуба", "zahnextraktion", "zahn gezogen", "extracción dental", "extraction dentaire"]).dental(),
        procedure("root-canal", "Root canal treatment", bodyPart: "mouth", tags: ["dental"], synonyms: ["root canal", "endodontic treatment", "лечение каналов", "депульпирование", "лікування каналів", "wurzelbehandlung", "endodoncia", "tratamiento de conducto", "dévitalisation", "traitement de canal"]).dental(),
        procedure("dental-crown", "Dental crown", bodyPart: "mouth", tags: ["dental"], synonyms: ["crown", "коронка", "зубная коронка", "зубна коронка", "zahnkrone", "krone", "corona dental", "couronne dentaire"]).dental(),
        procedure("dental-xray", "Dental X-ray", bodyPart: "mouth", tags: ["dental"], synonyms: ["dental x-ray", "tooth x-ray", "рентген зуба", "снимок зуба", "zahnröntgen", "radiografía dental", "radio dentaire"]).dental(),
        procedure("fissure-sealant", "Fissure sealant", bodyPart: "mouth", tags: ["dental"], synonyms: ["sealant", "dental sealant", "герметизация фиссур", "герметизація фісур", "fissurenversiegelung", "sellador de fosas y fisuras", "scellement des sillons"]).dental(),
        procedure("checkup", "General checkup", synonyms: ["check-up", "physical", "physical exam", "annual checkup", "medical checkup", "диспансеризация", "медосмотр", "профосмотр", "медогляд", "профілактичний огляд", "vorsorgeuntersuchung", "gesundheitscheck", "chequeo médico", "revisión médica", "bilan de santé", "examen médical"]),
        procedure("eye-exam", "Eye exam", bodyPart: "eyes", synonyms: ["eye test", "vision test", "eye checkup", "проверка зрения", "осмотр у окулиста", "перевірка зору", "огляд в окуліста", "sehtest", "augenuntersuchung", "examen de la vista", "revisión ocular", "examen de la vue", "contrôle de la vue"]),
        procedure("hearing-test", "Hearing test", bodyPart: "ears", synonyms: ["audiometry", "проверка слуха", "аудиометрия", "перевірка слуху", "аудіометрія", "hörtest", "prueba de audición", "audiometría", "test auditif", "audiométrie"]),
        procedure("ear-cleaning", "Ear wax removal", bodyPart: "ears", synonyms: ["ear cleaning", "ear syringing", "earwax removal", "чистка ушей", "удаление серной пробки", "чистка вух", "видалення сірчаної пробки", "ohrenreinigung", "ohrenschmalzentfernung", "limpieza de oídos", "extracción de cerumen", "nettoyage des oreilles", "retrait du bouchon de cérumen"]),
        procedure("skin-check", "Skin check", bodyPart: "skin", synonyms: ["mole check", "skin exam", "осмотр родинок", "осмотр у дерматолога", "огляд родимок", "огляд у дерматолога", "hautkrebsvorsorge", "hautcheck", "revisión de lunares", "revisión dermatológica", "contrôle des grains de beauté", "examen de la peau"]),
        procedure("blood-test", "Blood test", synonyms: ["blood draw", "blood sample", "анализ крови", "забор крови", "аналіз крові", "забір крові", "blutabnahme", "blutentnahme", "análisis de sangre", "extracción de sangre", "prise de sang", "analyse de sang"]),
        procedure("ecg", "ECG", bodyPart: "heart", synonyms: ["ekg", "electrocardiogram", "экг", "электрокардиограмма", "екг", "електрокардіограма", "elektrokardiogramm", "electrocardiograma", "électrocardiogramme"]),
        procedure("mammogram", "Mammogram", bodyPart: "chest", tags: ["screening"], synonyms: ["mammography", "breast screening", "маммография", "мамографія", "mammographie", "mamografía"]),
        procedure("pap-smear", "Cervical screening (Pap smear)", tags: ["screening"], synonyms: ["pap smear", "pap test", "smear test", "cervical smear", "мазок на цитологию", "пап-тест", "мазок на цитологію", "pap-abstrich", "krebsabstrich", "citología", "papanicolau", "frottis", "frottis cervical"]),
        procedure("colonoscopy", "Colonoscopy", bodyPart: "abdomen", tags: ["screening"], synonyms: ["колоноскопия", "колоноскопія", "darmspiegelung", "koloskopie", "colonoscopia", "coloscopie"]),
        procedure("physiotherapy", "Physiotherapy session", synonyms: ["physio", "physiotherapy", "physical therapy", "физиотерапия", "лфк", "фізіотерапія", "physiotherapie", "krankengymnastik", "fisioterapia", "kinésithérapie", "kiné"]),
        procedure("massage", "Massage", bodyPart: "muscles", synonyms: ["massage therapy", "массаж", "масаж", "masaje"]),
        procedure("blood-donation", "Blood donation", synonyms: ["donated blood", "донорство крови", "сдача крови", "донорство крові", "здача крові", "blutspende", "donación de sangre", "don du sang"]),
    ]

    /// What a person is down with, from "something is wrong" to a named disease (presets.ts `ILLNESS_PRESETS`).
    static let illnesses: [HealthPreset] = [
        HealthPreset(id: "unwell", title: "Feeling unwell", kind: .illness, synonyms: ["sick", "ill", "unwell", "not feeling well", "malaise", "болею", "заболел", "заболела", "недомогание", "нездоровится", "хворію", "нездужання", "krank", "unwohlsein", "enfermo", "malestar", "malade"]),
        HealthPreset(id: "infection", title: "Infection", kind: .illness, synonyms: ["инфекция", "інфекція", "infektion", "infección"], broader: "unwell"),
        HealthPreset(id: "respiratory-infection", title: "Respiratory infection", kind: .illness, synonyms: ["uri", "urti", "chest infection", "орви", "орз", "грві", "atemwegsinfekt", "infección respiratoria", "infection respiratoire"], broader: "infection"),
        HealthPreset(id: "cold-or-flu", title: "Cold or flu", kind: .illness, synonyms: ["cold/flu", "простуда или грипп", "застуда чи грип", "erkältung oder grippe", "resfriado o gripe", "rhume ou grippe"], broader: "respiratory-infection"),
        HealthPreset(id: "stomach-bug", title: "Stomach bug", kind: .illness, synonyms: ["tummy bug", "upset stomach", "кишечная инфекция", "расстройство желудка", "кишкова інфекція", "magen-darm", "magen-darm-infekt", "malestar estomacal"], broader: "unwell"),
        HealthPreset(id: "allergy", title: "Allergy flare-up", kind: .illness, synonyms: ["allergy", "allergies", "allergy flare", "аллергия", "алергія", "allergie", "alergia"], broader: "unwell"),
        HealthPreset(id: "common-cold", title: "Common cold", kind: .illness, synonyms: ["cold", "a cold", "простуда", "застуда", "erkältung", "resfriado", "catarro", "rhume"], broader: "cold-or-flu"),
        HealthPreset(id: "flu", title: "Flu", kind: .illness, synonyms: ["influenza", "the flu", "грипп", "грип", "grippe", "gripe"], broader: "cold-or-flu"),
        HealthPreset(id: "covid", title: "COVID-19", kind: .illness, synonyms: ["covid", "coronavirus", "sars-cov-2", "ковид", "коронавирус", "ковід", "коронавірус", "corona"], broader: "cold-or-flu"),
        HealthPreset(id: "tonsillitis", title: "Tonsillitis or strep throat", kind: .illness, synonyms: ["tonsillitis", "strep throat", "strep", "ангина", "тонзиллит", "ангіна", "тонзиліт", "mandelentzündung", "amigdalitis", "angine"], broader: "respiratory-infection"),
        HealthPreset(id: "sinusitis", title: "Sinusitis", kind: .illness, synonyms: ["sinus infection", "синусит", "гайморит", "nasennebenhöhlenentzündung", "sinusite"], broader: "respiratory-infection"),
        HealthPreset(id: "bronchitis", title: "Bronchitis", kind: .illness, synonyms: ["бронхит", "бронхіт", "bronquitis", "bronchite"], broader: "respiratory-infection"),
        HealthPreset(id: "pneumonia", title: "Pneumonia", kind: .illness, synonyms: ["пневмония", "воспаление лёгких", "пневмонія", "запалення легень", "lungenentzündung", "neumonía", "pneumonie"], broader: "respiratory-infection"),
        HealthPreset(id: "ear-infection", title: "Ear infection", kind: .illness, synonyms: ["otitis", "otitis media", "отит", "mittelohrentzündung", "otite"], broader: "infection"),
        HealthPreset(id: "conjunctivitis", title: "Conjunctivitis", kind: .illness, synonyms: ["pink eye", "конъюнктивит", "кон'юнктивіт", "bindehautentzündung", "conjuntivitis", "conjonctivite"], broader: "infection"),
        HealthPreset(id: "uti", title: "Urinary tract infection", kind: .illness, synonyms: ["uti", "cystitis", "bladder infection", "цистит", "blasenentzündung", "harnwegsinfekt", "cistitis", "infección de orina", "cystite"], broader: "infection"),
        HealthPreset(id: "chickenpox", title: "Chickenpox", kind: .illness, synonyms: ["varicella", "ветрянка", "ветряная оспа", "вітрянка", "windpocken", "varicela", "varicelle"], broader: "infection"),
        HealthPreset(id: "gastroenteritis", title: "Stomach flu (gastroenteritis)", kind: .illness, synonyms: ["stomach flu", "gastroenteritis", "gastro", "кишечный грипп", "гастроэнтерит", "ротавирус", "кишковий грип", "гастроентерит", "ротавірус", "magen-darm-grippe", "gastro-entérite"], broader: "stomach-bug"),
        HealthPreset(id: "food-poisoning", title: "Food poisoning", kind: .illness, synonyms: ["пищевое отравление", "отравление", "харчове отруєння", "отруєння", "lebensmittelvergiftung", "intoxicación alimentaria", "intoxication alimentaire"], broader: "stomach-bug"),
        HealthPreset(id: "hay-fever", title: "Hay fever", kind: .illness, synonyms: ["hayfever", "pollen allergy", "seasonal allergy", "поллиноз", "сенная лихорадка", "поліноз", "heuschnupfen", "fiebre del heno", "rhume des foins"], broader: "allergy"),
    ]

    /// Everyday medicines, each under its active ingredient (presets.ts `MEDICATION_PRESETS`): that
    /// is the title an entry is saved with; the brand names people know them by are synonyms.
    static let medications: [HealthPreset] = [
        HealthPreset(id: "paracetamol", title: "Paracetamol", kind: .medication, synonyms: ["acetaminophen", "apap", "tylenol", "panadol", "calpol", "efferalgan", "doliprane", "dafalgan", "ben-u-ron", "gelocatil", "apiretal", "tempra", "парацетамол", "панадол", "эффералган", "ефералган", "цефекон", "paracétamol"]),
        HealthPreset(id: "ibuprofen", title: "Ibuprofen", kind: .medication, synonyms: ["advil", "motrin", "nurofen", "brufen", "ibuprom", "dolormin", "espidifen", "dalsy", "ибупрофен", "нурофен", "ібупрофен", "ibuprofeno", "ibuprofène"]),
        HealthPreset(id: "aspirin", title: "Aspirin", kind: .medication, synonyms: ["acetylsalicylic acid", "asa", "aspirina", "aspirine", "aspégic", "аспирин", "ацетилсалициловая кислота", "упсарин упса", "аспірин", "ацетилсаліцилова кислота", "acetylsalicylsäure", "ácido acetilsalicílico", "acide acétylsalicylique"]),
        HealthPreset(id: "naproxen", title: "Naproxen", kind: .medication, synonyms: ["aleve", "naprosyn", "anaprox", "nalgesin", "antalgin", "напроксен", "налгезин", "naproxeno", "naproxène"]),
        HealthPreset(id: "diclofenac", title: "Diclofenac", kind: .medication, synonyms: ["voltaren", "voltarol", "voltarène", "cataflam", "диклофенак", "вольтарен", "ортофен", "диклак", "диклоберл", "diclofenaco", "diclofénac"]),
        HealthPreset(id: "metamizole", title: "Metamizole", kind: .medication, synonyms: ["dipyrone", "metamizol", "novalgin", "novaminsulfon", "nolotil", "analgin", "dipirona", "метамизол", "анальгин", "метамізол", "анальгін", "métamizole"]),
        HealthPreset(id: "cetirizine", title: "Cetirizine", kind: .medication, synonyms: ["zyrtec", "zirtec", "reactine", "цетиризин", "зиртек", "зіртек", "цетрин", "зодак", "cetirizin", "cetirizina", "cétirizine"]),
        HealthPreset(id: "loratadine", title: "Loratadine", kind: .medication, synonyms: ["claritin", "clarityn", "claritine", "clarityne", "лоратадин", "кларитин", "ломилан", "loratadin", "loratadina"]),
        HealthPreset(id: "fexofenadine", title: "Fexofenadine", kind: .medication, synonyms: ["allegra", "telfast", "фексофенадин", "телфаст", "аллегра", "фексадин", "fexofenadin", "fexofenadina", "fexofénadine"]),
        HealthPreset(id: "diphenhydramine", title: "Diphenhydramine", kind: .medication, synonyms: ["дифенгидрамин", "димедрол", "дифенгідрамін", "diphenhydramin", "difenhidramina", "diphénhydramine"]),
        HealthPreset(id: "omeprazole", title: "Omeprazole", kind: .medication, synonyms: ["prilosec", "losec", "mopral", "antra", "omep", "омепразол", "омез", "ультоп", "лосек", "omeprazol", "oméprazole"]),
        HealthPreset(id: "famotidine", title: "Famotidine", kind: .medication, synonyms: ["pepcid", "фамотидин", "квамател", "famotidin", "famotidina"]),
        HealthPreset(id: "loperamide", title: "Loperamide", kind: .medication, synonyms: ["imodium", "lopedium", "fortasec", "лоперамид", "имодиум", "лопедиум", "лоперамід", "імодіум", "loperamid", "loperamida", "lopéramide"]),
        HealthPreset(id: "simethicone", title: "Simethicone", kind: .medication, synonyms: ["simeticone", "gas-x", "mylicon", "infacol", "espumisan", "sab simplex", "lefax", "aero-red", "симетикон", "эспумизан", "еспумізан", "боботик", "саб симплекс", "simeticon", "simeticona", "siméticone"]),
        HealthPreset(id: "drotaverine", title: "Drotaverine", kind: .medication, synonyms: ["no-spa", "nospa", "no-shpa", "дротаверин", "но-шпа", "но шпа", "ношпа", "drotaverin", "drotaverina", "drotavérine"]),
        HealthPreset(id: "activated-charcoal", title: "Activated charcoal", kind: .medication, synonyms: ["charcoal", "charcoal tablets", "activated carbon", "активированный уголь", "уголь", "активоване вугілля", "вугілля", "aktivkohle", "kohletabletten", "carbón activado", "charbon actif", "charbon activé"]),
        HealthPreset(id: "oral-rehydration-salts", title: "Oral rehydration salts", kind: .medication, synonyms: ["ors", "oral rehydration solution", "rehydration salts", "electrolytes", "pedialyte", "dioralyte", "elotrans", "regidron", "регидрон", "регідрон", "elektrolyte", "suero oral", "sales de rehidratación oral", "sro"]),
        HealthPreset(id: "xylometazoline", title: "Xylometazoline", kind: .medication, synonyms: ["otrivin", "otrivine", "otriven", "olynth", "ксилометазолин", "ксилометазолін", "отривин", "галазолин", "ксимелин", "снуп", "xylometazolin", "xilometazolina", "xylométazoline"]),
        HealthPreset(id: "oxymetazoline", title: "Oxymetazoline", kind: .medication, synonyms: ["afrin", "nasivin", "respibien", "aturgyl", "оксиметазолин", "оксиметазолін", "називин", "назол", "oxymetazolin", "oximetazolina", "oxymétazoline"]),
        HealthPreset(id: "dextromethorphan", title: "Dextromethorphan", kind: .medication, synonyms: ["dxm", "delsym", "декстрометорфан", "dextrometorfano", "dextrométhorphane"]),
        HealthPreset(id: "guaifenesin", title: "Guaifenesin", kind: .medication, synonyms: ["guaiphenesin", "mucinex", "гвайфенезин", "guaifenesina", "guaïfénésine"]),
        HealthPreset(id: "ambroxol", title: "Ambroxol", kind: .medication, synonyms: ["mucosolvan", "lasolvan", "ambrobene", "mucosan", "амброксол", "лазолван", "амбробене"]),
        HealthPreset(id: "acetylcysteine", title: "Acetylcysteine", kind: .medication, synonyms: ["nac", "n-acetylcysteine", "acc", "fluimucil", "mucomyst", "ацетилцистеин", "ацц", "флуимуцил", "ацетилцистеїн", "acetylcystein", "acetilcisteína", "acétylcystéine"]),
        HealthPreset(id: "amoxicillin", title: "Amoxicillin", kind: .medication, synonyms: ["amoxil", "clamoxyl", "амоксициллин", "флемоксин", "флемоксин солютаб", "амосин", "оспамокс", "амоксицилін", "amoxicilina", "amoxicilline"]),
        HealthPreset(id: "salbutamol", title: "Salbutamol", kind: .medication, synonyms: ["albuterol", "ventolin", "ventoline", "proair", "proventil", "sultanol", "сальбутамол", "вентолин", "вентолін"]),
        HealthPreset(id: "hydrocortisone", title: "Hydrocortisone", kind: .medication, synonyms: ["hydrocortisone cream", "cortizone-10", "cortaid", "гидрокортизон", "гідрокортизон", "hydrocortison", "hidrocortisona"]),
        HealthPreset(id: "melatonin", title: "Melatonin", kind: .medication, synonyms: ["circadin", "мелатонин", "мелаксен", "мелатонін", "melatonina", "mélatonine"]),
        HealthPreset(id: "vitamin-d", title: "Vitamin D", kind: .medication, synonyms: ["vitamin d3", "d3", "cholecalciferol", "colecalciferol", "vigantol", "vigantoletten", "dekristol", "витамин d", "витамин д", "витамин d3", "холекальциферол", "аквадетрим", "вигантол", "вітамін d", "вітамін д", "vitamina d", "vitamine d"]),
        HealthPreset(id: "vitamin-c", title: "Vitamin C", kind: .medication, synonyms: ["ascorbic acid", "витамин c", "витамин с", "аскорбиновая кислота", "аскорбинка", "вітамін c", "вітамін с", "аскорбінова кислота", "ascorbinsäure", "vitamina c", "ácido ascórbico", "vitamine c", "acide ascorbique"]),
        HealthPreset(id: "iron", title: "Iron", kind: .medication, synonyms: ["iron supplement", "iron tablets", "ferrous sulfate", "ferrous sulphate", "ferrous fumarate", "tardyferon", "железо", "препарат железа", "залізо", "препарат заліза", "eisen", "eisentabletten", "hierro", "fer"]),
        HealthPreset(id: "magnesium", title: "Magnesium", kind: .medication, synonyms: ["magnesium supplement", "magnesium citrate", "магний", "магній", "magnesio", "magnésium"]),
    ]

    static let events: [HealthPreset] = [
        HealthPreset(id: "took-medication", title: "Took medication", kind: .medication),
        HealthPreset(id: "vaccination", title: "Vaccination", kind: .medication, tags: ["vaccine"]),
        HealthPreset(id: "doctor-visit", title: "Doctor visit", kind: .letter),
        HealthPreset(id: "injury", title: "Injury", kind: .symptom, tags: ["injury"], synonyms: ["trauma", "травма", "ушиб", "verletzung", "lesión", "herida", "blessure"]),
        HealthPreset(id: "allergic-reaction", title: "Allergic reaction", kind: .symptom, tags: ["allergy"], synonyms: ["аллергическая реакция", "аллергия", "алергічна реакція", "алергія", "allergische reaktion", "reacción alérgica", "réaction allergique"]),
        HealthPreset(id: "fainting", title: "Fainting", kind: .symptom, bodyPart: "head", synonyms: ["fainted", "passed out", "syncope", "обморок", "потерял сознание", "потеряла сознание", "непритомність", "знепритомнів", "ohnmacht", "desmayo", "síncope", "évanouissement"]),
    ]

    static let all = measurements + symptoms + illnesses + procedures + medications + events

    /// The ratings of how something was (sleep quality, mood): measurements with a 1–10 scale. A
    /// quick bar asked for `ratings` lists them after its kinds: how someone feels is asked for
    /// beside the symptoms.
    static let ratings = measurements.filter { $0.scale != nil }

    /// The lists a quick bar offers, by the kind of entry it saves.
    private static let quick: [HealthKind: [HealthPreset]] = [
        .measurement: measurements, .symptom: symptoms, .illness: illnesses, .medication: medications,
        .procedure: procedures,
    ]

    /// Presets of these kinds ordered for a quick bar (presets.ts `presetOrder`): the ones this
    /// person has recorded before first, most recently used first, then the rest in list order;
    /// `entries` newest first. An entry counts under any name it was saved with: "Cough", "кашель".
    static func presetOrder(_ kinds: [HealthKind], _ entries: [HealthEntry], ratings: Bool = false) -> [HealthPreset] {
        let list = kinds.flatMap { quick[$0] ?? [] } + (ratings ? HealthPresets.ratings : [])
        var used: [HealthPreset] = []
        for e in entries {
            if let p = presetOf(kind: e.kind, title: e.title), list.contains(p), !used.contains(p) { used.append(p) }
        }
        return used + list.filter { !used.contains($0) }
    }

    static func find(_ id: String) -> HealthPreset? {
        all.first { $0.id == id }
    }

    /// Presets that start an entry of this kind, in list order, for the chips above the form.
    static func presets(for kind: HealthKind) -> [HealthPreset] {
        all.filter { $0.kind == kind }
    }

    private static func measurement(
        _ id: String, _ title: String, _ unit: String, pair: (String, String)? = nil, bodyPart: String? = nil,
        scale: [String]? = nil, synonyms: [String] = []
    ) -> HealthPreset {
        HealthPreset(
            id: id, title: title, kind: .measurement, bodyPart: bodyPart, unit: unit,
            pair: pair.map { [$0.0, $0.1] }, scale: scale, synonyms: synonyms
        )
    }

    private static func procedure(
        _ id: String, _ title: String, bodyPart: String? = nil, tags: [String] = [], synonyms: [String] = []
    ) -> HealthPreset {
        HealthPreset(id: id, title: title, kind: .procedure, bodyPart: bodyPart, tags: tags, synonyms: synonyms)
    }

    private static func symptom(
        _ id: String, _ title: String, _ bodyPart: String, tags: [String] = [], synonyms: [String] = []
    ) -> HealthPreset {
        HealthPreset(id: id, title: title, kind: .symptom, bodyPart: bodyPart, tags: tags, synonyms: synonyms)
    }
}

extension HealthPresets {
    private static func loose(_ x: String) -> String {
        x.precomposedStringWithCompatibilityMapping.lowercased()
            .replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "ʼ", with: "'")
            .replacingOccurrences(of: "ё", with: "е")
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// The preset a saved entry names: one of the same kind whose title or a synonym equals the
    /// entry's title (presets.ts `presetOf`). Entries keep the English title they were saved with
    /// ("Headache"), or whatever name the person typed ("головная боль"); this is how both show in
    /// the UI language.
    static func presetOf(kind: HealthKind, title: String) -> HealthPreset? {
        byName[kind]?[loose(title)]
    }

    /// Every preset under each of its names, worked out once: the log looks up every entry each time
    /// it is drawn. The first preset in list order keeps a name two of them share.
    private static let byName: [HealthKind: [String: HealthPreset]] = {
        var out: [HealthKind: [String: HealthPreset]] = [:]
        for p in all {
            for name in ([p.title] + p.synonyms).map(loose) where out[p.kind]?[name] == nil {
                out[p.kind, default: [:]][name] = p
            }
        }
        return out
    }()

    private static func names(_ p: HealthPreset, _ label: (HealthPreset) -> String) -> [String] {
        ([label(p), p.title] + p.synonyms).map(loose)
    }

    /// Presets whose shown name, English title or a synonym match what is being typed (presets.ts
    /// `searchPresets`): the one it names exactly first, then names that start with it, then names
    /// with a word that does, then names that contain it, each group in `order`. Empty text matches
    /// everything.
    static func search(_ order: [HealthPreset], _ text: String, _ label: (HealthPreset) -> String) -> [HealthPreset] {
        let q = loose(text)
        if q.isEmpty { return order }
        func rank(_ p: HealthPreset) -> Int {
            let ns = names(p, label)
            if ns.contains(q) { return 0 }
            if ns.contains(where: { $0.hasPrefix(q) }) { return 1 }
            let words = ns.flatMap { $0.split(whereSeparator: { $0.isWhitespace || "(/-".contains($0) }) }
            if words.contains(where: { $0.hasPrefix(q) }) { return 2 }
            return ns.contains(where: { $0.contains(q) }) ? 3 : 4
        }
        // Grouped by rank rather than sorted: `sorted` does not promise to keep equal ranks in order.
        let ranked = order.map { (preset: $0, rank: rank($0)) }
        return (0..<4).flatMap { r in ranked.filter { $0.rank == r }.map { $0.preset } }
    }

    /// The preset that typed text names exactly: its shown name, English title or a synonym.
    static func named(_ order: [HealthPreset], _ text: String, _ label: (HealthPreset) -> String) -> HealthPreset? {
        let q = loose(text)
        return q.isEmpty ? nil : order.first { names($0, label).contains(q) }
    }

    /// The other name typed text found a preset by, when the shown one does not have it (presets.ts
    /// `foundBy`): "nuro" finds Ibuprofen by "nurofen". "" when the shown name matches or nothing is typed.
    static func foundBy(_ p: HealthPreset, _ text: String, _ label: (HealthPreset) -> String) -> String {
        let q = loose(text)
        if q.isEmpty || loose(label(p)).contains(q) { return "" }
        return p.synonyms.first { loose($0).hasPrefix(q) } ?? p.synonyms.first { loose($0).contains(q) } ?? ""
    }

    /// A step of a rating as the picker names it (presets.ts `scaleStep`): "7/10", with what the
    /// ends mean on 1 and 10.
    static func scaleStep(_ scale: [String], _ n: Int, outOfTen: (Int) -> String, _ t: (String) -> String) -> String {
        guard scale.count == 2, n == 1 || n == 10 else { return outOfTen(n) }
        return "\(outOfTen(n)) · \(t("scale.\(n == 1 ? scale[0] : scale[1])"))"
    }

    /// The symptom preset an entry names, by its title or a synonym (presets.ts `symptomPreset`).
    static func symptomPreset(_ title: String) -> HealthPreset? {
        presetOf(kind: .symptom, title: title).flatMap { symptoms.contains($0) ? $0 : nil }
    }

    /// What tells one symptom from another in a person's log: its preset, else its title as typed.
    static func symptomKey(_ title: String) -> String {
        symptomPreset(title)?.id ?? title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// An illness's names from the one given to the widest (presets.ts `illnessNames`): its preset and
    /// every broader one, or for an illness in the person's own words that name and then the widest,
    /// which anything refines.
    static func illnessNames(_ title: String) -> [String] {
        var out: [String] = []
        var p = presetOf(kind: .illness, title: title)
        if p == nil { out.append(title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }
        while let one = p {
            out.append(one.id)
            p = illnesses.first { $0.id == one.broader }
        }
        return out.contains("unwell") ? out : out + ["unwell"]
    }

    /// Whether two illness names can be one illness: the same, or one a wider name for the other.
    static func sameIllness(_ a: String, _ b: String) -> Bool {
        let x = illnessNames(a), y = illnessNames(b)
        return y.contains(x[0]) || x.contains(y[0])
    }

    /// An entry's title as the screen shows it: the preset's name in the UI language, else as saved.
    static func entryTitle(_ e: HealthEntry, _ t: (String) -> String) -> String {
        presetOf(kind: e.kind, title: e.title).map { t("preset.\($0.id)") } ?? e.title
    }
}

extension HealthPreset {
    /// A dental preset: its entries say which teeth, on the tooth chart.
    func dental(milkFirst: Bool = false) -> HealthPreset {
        var p = self
        p.teeth = true
        p.milkFirst = milkFirst
        return p
    }
}
