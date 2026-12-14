package com.hearth.health

import com.hearth.data.HealthKind
import java.text.Normalizer

/**
 * Port of frontend/src/health/presets.ts: common situations offered as one-tap starting points for
 * an entry. A preset only prefills the form. `title` is what is stored (English, like the web);
 * the screen shows the translation under `preset.<id>`. Generated from the web list; keep the ids,
 * and keep it in step: PresetsTest compares ids and synonyms with the web's files.
 */
data class HealthPreset(
    val id: String,
    val title: String,
    val kind: HealthKind,
    val bodyPart: String = "",
    val tags: List<String> = emptyList(),
    /** Measurements only. */
    val unit: String = "",
    /** Measurements with two numbers (systolic/diastolic): the i18n suffixes of `preset.pair.*`. */
    val pair: Pair<String, String>? = null,
    val step: Double? = null,
    /** Ratings from 1 to 10 of how something was (sleep, mood): what 1 and 10 mean, as `scale.<word>`. */
    val scale: Pair<String, String>? = null,
    /**
     * Other names for the same thing, as people type them or documents say them (English, Russian,
     * Ukrainian, German, Spanish, French). The name in the UI language is `preset.<id>`.
     */
    val synonyms: List<String> = emptyList(),
    /** Dental: which teeth, on the tooth chart (stored in `details`, health/Teeth.kt). */
    val teeth: Boolean = false,
    /** The tooth chart opens on the milk teeth (teething). */
    val milkFirst: Boolean = false,
)

val MEASUREMENT_PRESETS = listOf(
    HealthPreset("temperature", "Body temperature", HealthKind.MEASUREMENT, unit = "°C", step = 0.1, bodyPart = "armpit", synonyms = listOf("temperature", "temp", "body temp", "температура", "t°")),
    HealthPreset("blood-pressure", "Blood pressure", HealthKind.MEASUREMENT, bodyPart = "heart", unit = "mmHg", pair = "systolic" to "diastolic", step = 1.0, synonyms = listOf("bp", "давление", "артериальное давление")),
    HealthPreset("heart-rate", "Heart rate", HealthKind.MEASUREMENT, bodyPart = "heart", unit = "bpm", step = 1.0, synonyms = listOf("pulse", "hr", "resting heart rate", "пульс", "чсс")),
    HealthPreset("spo2", "Blood oxygen (SpO₂)", HealthKind.MEASUREMENT, bodyPart = "lungs", unit = "%", step = 1.0, synonyms = listOf("spo2", "oxygen saturation", "blood oxygen", "сатурация")),
    HealthPreset("weight", "Weight", HealthKind.MEASUREMENT, unit = "kg", step = 0.1, synonyms = listOf("body mass", "body weight", "mass", "вес", "масса тела", "масса")),
    HealthPreset("height", "Height", HealthKind.MEASUREMENT, unit = "cm", step = 0.5, synonyms = listOf("body height", "length", "stature", "рост", "длина тела")),
    HealthPreset("glucose", "Blood glucose", HealthKind.MEASUREMENT, unit = "mmol/L", step = 0.1, synonyms = listOf("glucose", "blood sugar", "sugar", "сахар", "глюкоза", "сахар крови")),
    HealthPreset("sleep", "Sleep", HealthKind.MEASUREMENT, unit = "h", step = 0.25, synonyms = listOf("sleep duration", "time asleep", "сон")),
    HealthPreset("peak-flow", "Peak flow", HealthKind.MEASUREMENT, bodyPart = "lungs", unit = "L/min", step = 5.0),
    HealthPreset("respiratory-rate", "Breathing rate", HealthKind.MEASUREMENT, bodyPart = "lungs", unit = "breaths/min", step = 1.0),
    HealthPreset("waist", "Waist circumference", HealthKind.MEASUREMENT, bodyPart = "abdomen", unit = "cm", step = 0.5, synonyms = listOf("waist", "талия", "обхват талии")),
    HealthPreset("hip", "Hip circumference", HealthKind.MEASUREMENT, bodyPart = "hips", unit = "cm", step = 0.5, synonyms = listOf("hips", "hip", "бедра", "обхват бедер")),
    HealthPreset("body-fat", "Body fat", HealthKind.MEASUREMENT, unit = "%", step = 0.1, synonyms = listOf("body fat percentage", "fat", "жир", "процент жира")),
    HealthPreset("muscle-mass", "Muscle mass", HealthKind.MEASUREMENT, unit = "%", step = 0.1),
    HealthPreset("head-circumference", "Head circumference", HealthKind.MEASUREMENT, bodyPart = "head", unit = "cm", step = 0.5, synonyms = listOf("head", "окружность головы")),
    HealthPreset("steps", "Steps", HealthKind.MEASUREMENT, unit = "steps", step = 100.0, synonyms = listOf("step count", "шаги")),
    HealthPreset("water", "Water drunk", HealthKind.MEASUREMENT, unit = "L", step = 0.1, synonyms = listOf("water", "dietary water", "вода")),
    HealthPreset("mood", "Mood", HealthKind.MEASUREMENT, unit = "/10", step = 1.0, scale = "bad" to "good", synonyms = listOf("настроение")),
    HealthPreset("stress", "Stress", HealthKind.MEASUREMENT, unit = "/10", step = 1.0, scale = "low" to "high", synonyms = listOf("стресс")),
    HealthPreset("sleep-quality", "Sleep quality", HealthKind.MEASUREMENT, unit = "/10", step = 1.0, scale = "bad" to "good", synonyms = listOf("quality of sleep", "качество сна", "якість сну", "schlafqualität", "calidad del sueño", "qualité du sommeil")),
    HealthPreset("energy", "Energy", HealthKind.MEASUREMENT, unit = "/10", step = 1.0, scale = "low" to "high", synonyms = listOf("energy level", "энергия", "бодрость", "енергія", "energie", "energía", "énergie")),
    HealthPreset("inr", "INR (blood clotting)", HealthKind.MEASUREMENT, unit = "ratio", step = 0.1),
)

val SYMPTOM_PRESETS = listOf(
    HealthPreset("headache", "Headache", HealthKind.SYMPTOM, bodyPart = "head", synonyms = listOf("head ache", "head pain", "головная боль", "болит голова", "головний біль", "болить голова", "kopfschmerzen", "kopfweh", "dolor de cabeza", "cefalea", "mal de tête", "maux de tête", "céphalée")),
    HealthPreset("migraine", "Migraine", HealthKind.SYMPTOM, bodyPart = "head", tags = listOf("migraine"), synonyms = listOf("мигрень", "мігрень", "migräne", "migraña", "jaqueca")),
    HealthPreset("fever", "Fever", HealthKind.SYMPTOM, bodyPart = "whole body", synonyms = listOf("high temperature", "pyrexia", "жар", "лихорадка", "повышенная температура", "гарячка", "підвищена температура", "fieber", "fiebre", "fièvre")),
    HealthPreset("chills", "Chills", HealthKind.SYMPTOM, bodyPart = "whole body", synonyms = listOf("shivering", "rigors", "озноб", "знобить", "schüttelfrost", "frösteln", "escalofríos", "frissons")),
    HealthPreset("fatigue", "Fatigue", HealthKind.SYMPTOM, bodyPart = "whole body", synonyms = listOf("tiredness", "tired", "exhaustion", "усталость", "утомляемость", "слабость", "втома", "слабкість", "müdigkeit", "erschöpfung", "cansancio", "agotamiento", "fatiga", "épuisement")),
    HealthPreset("dizziness", "Dizziness", HealthKind.SYMPTOM, bodyPart = "head", synonyms = listOf("dizzy", "vertigo", "lightheadedness", "головокружение", "кружится голова", "запаморочення", "schwindel", "mareo", "mareos", "vértigo", "vertiges", "étourdissements")),
    HealthPreset("nosebleed", "Nosebleed", HealthKind.SYMPTOM, bodyPart = "nose", synonyms = listOf("nose bleed", "epistaxis", "носовое кровотечение", "кровь из носа", "носова кровотеча", "nasenbluten", "sangrado nasal", "hemorragia nasal", "saignement de nez", "épistaxis")),
    HealthPreset("runny-nose", "Runny or blocked nose", HealthKind.SYMPTOM, bodyPart = "nose", synonyms = listOf("runny nose", "blocked nose", "stuffy nose", "congestion", "насморк", "заложенность носа", "нежить", "закладеність носа", "schnupfen", "verstopfte nase", "secreción nasal", "congestión nasal", "nez qui coule", "nez bouché", "rhume")),
    HealthPreset("sneezing", "Sneezing", HealthKind.SYMPTOM, bodyPart = "nose", tags = listOf("allergy"), synonyms = listOf("sneeze", "чихание", "чхання", "niesen", "estornudos", "éternuements")),
    HealthPreset("loss-of-smell", "Loss of smell or taste", HealthKind.SYMPTOM, bodyPart = "nose", synonyms = listOf("loss of smell", "loss of taste", "anosmia", "потеря обоняния", "потеря вкуса", "не чувствую запахов", "втрата нюху", "втрата смаку", "geruchsverlust", "geschmacksverlust", "pérdida del olfato", "pérdida del gusto", "perte de l'odorat", "perte du goût")),
    HealthPreset("sore-throat", "Sore throat", HealthKind.SYMPTOM, bodyPart = "throat", synonyms = listOf("throat pain", "боль в горле", "болит горло", "біль у горлі", "болить горло", "halsschmerzen", "dolor de garganta", "mal de gorge")),
    HealthPreset("hoarse-voice", "Hoarse voice", HealthKind.SYMPTOM, bodyPart = "throat", synonyms = listOf("hoarseness", "lost voice", "осиплость", "хрипота", "сел голос", "захриплість", "охриплість", "heiserkeit", "ronquera", "afonía", "enrouement", "voix enrouée")),
    HealthPreset("cough", "Cough", HealthKind.SYMPTOM, bodyPart = "lungs", synonyms = listOf("coughing", "кашель", "husten", "tos", "toux")),
    HealthPreset("phlegm", "Phlegm or sputum", HealthKind.SYMPTOM, bodyPart = "lungs", synonyms = listOf("sputum", "mucus in the chest", "мокрота", "мокротиння", "auswurf", "schleim", "flema", "esputo", "crachats", "glaires")),
    HealthPreset("wheezing", "Wheezing", HealthKind.SYMPTOM, bodyPart = "lungs", synonyms = listOf("wheeze", "whistling breath", "свистящее дыхание", "хрипы в груди", "свистяче дихання", "хрипи", "giemen", "pfeifende atmung", "sibilancias", "pitos", "respiration sifflante", "sifflements")),
    HealthPreset("shortness-of-breath", "Shortness of breath", HealthKind.SYMPTOM, bodyPart = "lungs", synonyms = listOf("breathlessness", "dyspnoea", "dyspnea", "одышка", "нехватка воздуха", "задишка", "atemnot", "kurzatmigkeit", "falta de aire", "disnea", "essoufflement", "dyspnée")),
    HealthPreset("chest-pain", "Chest pain", HealthKind.SYMPTOM, bodyPart = "chest", synonyms = listOf("боль в груди", "боль в грудной клетке", "біль у грудях", "brustschmerzen", "dolor de pecho", "dolor torácico", "douleur thoracique", "douleur à la poitrine")),
    HealthPreset("palpitations", "Palpitations", HealthKind.SYMPTOM, bodyPart = "heart", synonyms = listOf("racing heart", "heart pounding", "сердцебиение", "серцебиття", "herzklopfen", "herzrasen", "palpitaciones")),
    HealthPreset("nausea", "Nausea", HealthKind.SYMPTOM, bodyPart = "stomach", synonyms = listOf("feeling sick", "queasy", "тошнота", "подташнивает", "нудота", "übelkeit", "náuseas", "nausée", "nausées")),
    HealthPreset("vomiting", "Vomiting", HealthKind.SYMPTOM, bodyPart = "stomach", synonyms = listOf("being sick", "throwing up", "рвота", "блювання", "erbrechen", "vómitos", "vomissements")),
    HealthPreset("stool", "Stool", HealthKind.SYMPTOM, bodyPart = "abdomen", synonyms = listOf("bowel movement", "poo", "faeces", "stuhl", "stuhlgang", "стул", "кал", "випорожнення", "deposición", "heces", "selles")),
    HealthPreset("diarrhea", "Diarrhea", HealthKind.SYMPTOM, bodyPart = "abdomen", synonyms = listOf("diarrhoea", "loose stools", "диарея", "понос", "діарея", "пронос", "durchfall", "diarrea", "diarrhée")),
    HealthPreset("constipation", "Constipation", HealthKind.SYMPTOM, bodyPart = "abdomen", synonyms = listOf("запор", "закреп", "verstopfung", "estreñimiento")),
    HealthPreset("bloating", "Bloating", HealthKind.SYMPTOM, bodyPart = "abdomen", synonyms = listOf("bloated", "вздутие", "вздутие живота", "здуття", "здуття живота", "blähbauch", "hinchazón abdominal", "ballonnements")),
    HealthPreset("gas", "Wind or gas", HealthKind.SYMPTOM, bodyPart = "abdomen", synonyms = listOf("wind", "gas", "flatulence", "farting", "газы", "метеоризм", "гази", "blähungen", "flatulenz", "gases", "flatulencia", "flatulences", "gaz")),
    HealthPreset("stomach-ache", "Stomach ache", HealthKind.SYMPTOM, bodyPart = "stomach", synonyms = listOf("stomachache", "abdominal pain", "tummy ache", "боль в животе", "болит живот", "біль у животі", "болить живіт", "bauchschmerzen", "magenschmerzen", "dolor de estómago", "dolor abdominal", "mal de ventre", "mal à l'estomac", "douleur abdominale")),
    HealthPreset("loss-of-appetite", "Loss of appetite", HealthKind.SYMPTOM, bodyPart = "stomach", synonyms = listOf("no appetite", "poor appetite", "потеря аппетита", "нет аппетита", "втрата апетиту", "appetitlosigkeit", "pérdida de apetito", "falta de apetito", "perte d'appétit", "manque d’appétit")),
    HealthPreset("heartburn", "Heartburn", HealthKind.SYMPTOM, bodyPart = "chest", synonyms = listOf("acid reflux", "reflux", "изжога", "печія", "sodbrennen", "acidez", "ardor de estómago", "brûlures d'estomac", "pyrosis")),
    HealthPreset("urination", "Urination problems", HealthKind.SYMPTOM, bodyPart = "abdomen", synonyms = listOf("frequent urination", "peeing often", "polyuria", "частое мочеиспускание", "часто в туалет", "часте сечовипускання", "häufiges wasserlassen", "harndrang", "orinar con frecuencia", "micción frecuente", "envies fréquentes d’uriner", "pollakiurie")),
    HealthPreset("thirst", "Excessive thirst", HealthKind.SYMPTOM, bodyPart = "whole body", synonyms = listOf("thirst", "very thirsty", "polydipsia", "жажда", "сильная жажда", "спрага", "durst", "starker durst", "sed", "sed excesiva", "soif", "soif intense")),
    HealthPreset("dry-mouth", "Dry mouth", HealthKind.SYMPTOM, bodyPart = "mouth", synonyms = listOf("mouth dryness", "xerostomia", "сухость во рту", "сухість у роті", "mundtrockenheit", "trockener mund", "boca seca", "sequedad de boca", "bouche sèche", "sécheresse buccale")),
    HealthPreset("back-pain", "Back pain", HealthKind.SYMPTOM, bodyPart = "back", synonyms = listOf("backache", "боль в спине", "болит спина", "біль у спині", "болить спина", "rückenschmerzen", "dolor de espalda", "mal de dos")),
    HealthPreset("joint-pain", "Joint pain", HealthKind.SYMPTOM, bodyPart = "joints", synonyms = listOf("arthralgia", "aching joints", "боль в суставах", "болят суставы", "біль у суглобах", "gelenkschmerzen", "dolor articular", "dolor de articulaciones", "douleurs articulaires")),
    HealthPreset("muscle-pain", "Muscle pain", HealthKind.SYMPTOM, bodyPart = "muscles", synonyms = listOf("myalgia", "aching muscles", "боль в мышцах", "мышечная боль", "біль у м’язах", "muskelschmerzen", "dolor muscular", "douleurs musculaires")),
    HealthPreset("leg-cramps", "Leg cramps", HealthKind.SYMPTOM, bodyPart = "legs", synonyms = listOf("cramp in the leg", "calf cramp", "судороги в ногах", "сводит ногу", "судоми в ногах", "wadenkrampf", "beinkrämpfe", "calambres en las piernas", "calambre en la pierna", "crampes aux jambes", "crampe au mollet")),
    HealthPreset("rash", "Rash", HealthKind.SYMPTOM, bodyPart = "skin", synonyms = listOf("skin rash", "сыпь", "высыпания", "висип", "ausschlag", "hautausschlag", "sarpullido", "erupción", "éruption cutanée", "boutons")),
    HealthPreset("hives", "Hives", HealthKind.SYMPTOM, bodyPart = "skin", tags = listOf("allergy"), synonyms = listOf("urticaria", "nettle rash", "крапивница", "кропив'янка", "nesselsucht", "urtikaria", "urticaria aguda", "ronchas", "urticaire")),
    HealthPreset("itching", "Itching", HealthKind.SYMPTOM, bodyPart = "skin", synonyms = listOf("itch", "itchy skin", "зуд", "чешется", "свербіж", "juckreiz", "picor", "comezón", "démangeaisons", "prurit")),
    HealthPreset("bruising", "Bruising", HealthKind.SYMPTOM, bodyPart = "skin", synonyms = listOf("bruise", "bruises", "синяки", "синяк", "кровоподтёк", "синці", "blaue flecken", "bluterguss", "moratones", "hematomas", "bleus", "ecchymoses")),
    HealthPreset("cold-sore", "Cold sore", HealthKind.SYMPTOM, bodyPart = "mouth", synonyms = listOf("fever blister", "herpes labialis", "герпес на губах", "простуда на губе", "герпес на губі", "lippenherpes", "fieberbläschen", "herpes labial", "calentura", "bouton de fièvre", "herpès labial")),
    HealthPreset("hair-loss", "Hair loss", HealthKind.SYMPTOM, bodyPart = "head", synonyms = listOf("thinning hair", "alopecia", "выпадение волос", "облысение", "випадіння волосся", "haarausfall", "caída del cabello", "chute de cheveux", "perte de cheveux")),
    HealthPreset("eye-irritation", "Red or irritated eyes", HealthKind.SYMPTOM, bodyPart = "eyes", synonyms = listOf("eye irritation", "red eyes", "itchy eyes", "sore eyes", "раздражение глаз", "красные глаза", "подразнення очей", "augenreizung", "rote augen", "irritación ocular", "ojos rojos", "irritation des yeux", "yeux rouges")),
    HealthPreset("watery-eyes", "Watery eyes", HealthKind.SYMPTOM, bodyPart = "eyes", synonyms = listOf("teary eyes", "tearing", "слезотечение", "слезятся глаза", "сльозотеча", "сльозяться очі", "tränende augen", "ojos llorosos", "lagrimeo", "yeux larmoyants", "larmoiement")),
    HealthPreset("earache", "Earache", HealthKind.SYMPTOM, bodyPart = "ears", synonyms = listOf("ear pain", "боль в ухе", "болит ухо", "біль у вусі", "ohrenschmerzen", "dolor de oído", "mal d'oreille", "douleur à l'oreille")),
    HealthPreset("blocked-ears", "Blocked ears", HealthKind.SYMPTOM, bodyPart = "ears", synonyms = listOf("ear fullness", "plugged ears", "заложенность ушей", "заложило уши", "закладеність вух", "verstopfte ohren", "druck auf den ohren", "oídos tapados", "taponamiento de oídos", "oreilles bouchées")),
    HealthPreset("toothache", "Toothache", HealthKind.SYMPTOM, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("tooth pain", "зубная боль", "болит зуб", "зубний біль", "zahnschmerzen", "dolor de muelas", "dolor de dientes", "mal de dents", "rage de dents")),
    HealthPreset("tooth-sensitivity", "Sensitive teeth", HealthKind.SYMPTOM, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("sensitive tooth", "tooth sensitivity", "чувствительность зубов", "чувствительные зубы", "чутливість зубів", "empfindliche zähne", "schmerzempfindliche zähne", "sensibilidad dental", "dientes sensibles", "sensibilité dentaire", "dents sensibles")),
    HealthPreset("bleeding-gums", "Bleeding gums", HealthKind.SYMPTOM, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("gum bleeding", "кровоточивость десен", "кровоточат десны", "кровоточивість ясен", "zahnfleischbluten", "sangrado de encías", "encías sangrantes", "saignement des gencives", "gencives qui saignent")),
    HealthPreset("swollen-gums", "Swollen gums", HealthKind.SYMPTOM, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("gum swelling", "sore gums", "отек десны", "опухла десна", "набряк ясен", "zahnfleischschwellung", "geschwollenes zahnfleisch", "encías inflamadas", "gencives gonflées")),
    HealthPreset("loose-tooth", "Loose tooth", HealthKind.SYMPTOM, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("wobbly tooth", "шатается зуб", "шатающийся зуб", "хитається зуб", "wackelzahn", "lockerer zahn", "diente flojo", "dent qui bouge")),
    HealthPreset("broken-tooth", "Chipped or broken tooth", HealthKind.SYMPTOM, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("chipped tooth", "broken tooth", "cracked tooth", "скол зуба", "сломался зуб", "відколовся зуб", "abgebrochener zahn", "diente roto", "diente astillado", "dent cassée", "dent ébréchée")),
    HealthPreset("tooth-came-out", "Tooth came out", HealthKind.SYMPTOM, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("lost a tooth", "tooth fell out", "lost tooth", "выпал зуб", "випав зуб", "zahn ausgefallen", "se cayó un diente", "dent tombée")),
    HealthPreset("teething", "Teething", HealthKind.SYMPTOM, bodyPart = "mouth", tags = listOf("dental"), teeth = true, milkFirst = true, synonyms = listOf("cutting teeth", "прорезывание зубов", "режутся зубы", "прорізування зубів", "zahnen", "dentición", "poussée dentaire")),
    HealthPreset("insomnia", "Trouble sleeping", HealthKind.SYMPTOM, synonyms = listOf("insomnia", "sleeplessness", "can't sleep", "бессонница", "плохой сон", "безсоння", "schlaflosigkeit", "schlafstörungen", "insomnio", "insomnie")),
    HealthPreset("anxiety", "Anxiety", HealthKind.SYMPTOM, synonyms = listOf("anxious", "nervousness", "тревога", "тревожность", "тривога", "тривожність", "angst", "ängstlichkeit", "ansiedad", "anxiété")),
    HealthPreset("low-mood", "Low mood", HealthKind.SYMPTOM, synonyms = listOf("feeling down", "sadness", "плохое настроение", "подавленность", "пригнічений настрій", "niedergeschlagenheit", "gedrückte stimmung", "bajo estado de ánimo", "tristeza", "humeur triste", "déprime")),
    HealthPreset("period-pain", "Period pain", HealthKind.SYMPTOM, bodyPart = "abdomen", synonyms = listOf("menstrual pain", "menstrual cramps", "dysmenorrhoea", "dysmenorrhea", "болезненные месячные", "менструальная боль", "менструальний біль", "regelschmerzen", "menstruationsschmerzen", "dolor menstrual", "cólicos menstruales", "règles douloureuses", "douleurs menstruelles")),
    HealthPreset("night-sweats", "Night sweats", HealthKind.SYMPTOM, bodyPart = "whole body", synonyms = listOf("sweating at night", "ночная потливость", "потею ночью", "нічна пітливість", "nachtschweiß", "sudores nocturnos", "sueurs nocturnes")),
    HealthPreset("hot-flushes", "Hot flushes", HealthKind.SYMPTOM, bodyPart = "whole body", synonyms = listOf("flushing", "hot flushes", "hot flashes", "redness of the face", "приливы", "покраснение лица", "припливи", "почервоніння обличчя", "hitzewallungen", "gesichtsrötung", "sofocos", "rubor", "bouffées de chaleur", "rougeur du visage")),
    HealthPreset("swelling", "Swelling", HealthKind.SYMPTOM, synonyms = listOf("oedema", "edema", "swollen", "отёк", "отек", "отёки", "набряк", "schwellung", "ödem", "hinchazón", "gonflement", "œdème")),
    HealthPreset("numbness", "Numbness or tingling", HealthKind.SYMPTOM, synonyms = listOf("numbness", "tingling", "pins and needles", "онемение", "покалывание", "оніміння", "поколювання", "taubheit", "kribbeln", "entumecimiento", "hormigueo", "engourdissement", "picotements", "fourmillements")),
    HealthPreset("blurred-vision", "Blurred vision", HealthKind.SYMPTOM, bodyPart = "eyes", synonyms = listOf("blurry vision", "нечёткое зрение", "размытое зрение", "затуманене зору", "нечіткий зір", "verschwommenes sehen", "sehstörung", "visión borrosa", "vision floue")),
    HealthPreset("cold-intolerance", "Always feeling cold", HealthKind.SYMPTOM, bodyPart = "whole body", synonyms = listOf("cold intolerance", "feeling cold", "зябкость", "постоянно мёрзну", "мерзлякуватість", "kälteempfindlichkeit", "frieren", "intolerancia al frío", "frilosité", "intolérance au froid")),
    HealthPreset("confusion", "Confusion", HealthKind.SYMPTOM, bodyPart = "head", synonyms = listOf("disorientation", "спутанность сознания", "дезориентация", "сплутаність свідомості", "verwirrtheit", "desorientación", "confusión", "désorientation")),
    HealthPreset("difficulty-swallowing", "Difficulty swallowing", HealthKind.SYMPTOM, bodyPart = "throat", synonyms = listOf("trouble swallowing", "dysphagia", "трудно глотать", "затруднённое глотание", "дисфагия", "важко ковтати", "дисфагія", "schluckbeschwerden", "dysphagie", "dificultad para tragar", "disfagia", "difficulté à avaler")),
    HealthPreset("memory-loss", "Forgetfulness", HealthKind.SYMPTOM, bodyPart = "head", synonyms = listOf("memory loss", "memory problems", "забывчивость", "проблемы с памятью", "ухудшение памяти", "забудькуватість", "проблеми з пам’яттю", "vergesslichkeit", "gedächtnisprobleme", "olvidos", "pérdida de memoria", "oublis", "troubles de la mémoire", "perte de mémoire")),
    HealthPreset("mole-change", "New or changing mole", HealthKind.SYMPTOM, bodyPart = "skin", synonyms = listOf("changing mole", "new mole", "изменение родинки", "новая родинка", "зміна родимки", "нова родимка", "muttermal verändert", "neues muttermal", "lunar que cambia", "lunar nuevo", "grain de beauté qui change", "nouveau grain de beauté")),
    HealthPreset("stiffness", "Stiffness", HealthKind.SYMPTOM, bodyPart = "joints", synonyms = listOf("morning stiffness", "stiff joints", "скованность", "утренняя скованность", "скутість", "steifheit", "morgensteifigkeit", "rigidez", "raideur", "raideur matinale")),
    HealthPreset("cramps", "Muscle cramps", HealthKind.SYMPTOM, bodyPart = "muscles", synonyms = listOf("muscle spasms", "судороги", "спазмы мышц", "судоми", "muskelkrämpfe", "wadenkrämpfe", "calambres", "calambres musculares", "crampes", "crampes musculaires")),
    HealthPreset("tinnitus", "Ringing in the ears", HealthKind.SYMPTOM, bodyPart = "ears", synonyms = listOf("tinnitus", "buzzing in the ears", "шум в ушах", "звон в ушах", "шум у вухах", "дзвін у вухах", "ohrensausen", "ohrgeräusche", "zumbido de oídos", "acúfenos", "bourdonnements d'oreille", "acouphènes")),
)

/** Treatments and checkups done to the person: what happened, not how they felt. */
val PROCEDURE_PRESETS = listOf(
    HealthPreset("teeth-cleaning", "Teeth cleaning", HealthKind.PROCEDURE, bodyPart = "mouth", tags = listOf("dental"), synonyms = listOf("tooth cleaning", "dental cleaning", "scale and polish", "dental hygiene", "чистка зубов", "профессиональная чистка зубов", "чистка зубів", "професійна чистка зубів", "zahnreinigung", "professionelle zahnreinigung", "limpieza dental", "limpieza bucal", "détartrage", "nettoyage dentaire")),
    HealthPreset("dental-checkup", "Dental checkup", HealthKind.PROCEDURE, bodyPart = "mouth", tags = listOf("dental"), synonyms = listOf("dentist visit", "dental exam", "осмотр у стоматолога", "визит к стоматологу", "огляд у стоматолога", "zahnkontrolle", "kontrolle beim zahnarzt", "revisión dental", "chequeo dental", "contrôle dentaire", "visite chez le dentiste")),
    HealthPreset("dental-filling", "Dental filling", HealthKind.PROCEDURE, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("filling", "tooth filling", "пломба", "пломбирование зуба", "пломбування зуба", "zahnfüllung", "füllung", "empaste", "obturación", "plombage", "obturation dentaire")),
    HealthPreset("tooth-extraction", "Tooth extraction", HealthKind.PROCEDURE, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("extraction", "tooth removal", "удаление зуба", "видалення зуба", "zahnextraktion", "zahn gezogen", "extracción dental", "extraction dentaire")),
    HealthPreset("root-canal", "Root canal treatment", HealthKind.PROCEDURE, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("root canal", "endodontic treatment", "лечение каналов", "депульпирование", "лікування каналів", "wurzelbehandlung", "endodoncia", "tratamiento de conducto", "dévitalisation", "traitement de canal")),
    HealthPreset("dental-crown", "Dental crown", HealthKind.PROCEDURE, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("crown", "коронка", "зубная коронка", "зубна коронка", "zahnkrone", "krone", "corona dental", "couronne dentaire")),
    HealthPreset("dental-xray", "Dental X-ray", HealthKind.PROCEDURE, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("dental x-ray", "tooth x-ray", "рентген зуба", "снимок зуба", "zahnröntgen", "radiografía dental", "radio dentaire")),
    HealthPreset("fissure-sealant", "Fissure sealant", HealthKind.PROCEDURE, bodyPart = "mouth", tags = listOf("dental"), teeth = true, synonyms = listOf("sealant", "dental sealant", "герметизация фиссур", "герметизація фісур", "fissurenversiegelung", "sellador de fosas y fisuras", "scellement des sillons")),
    HealthPreset("checkup", "General checkup", HealthKind.PROCEDURE, synonyms = listOf("check-up", "physical", "physical exam", "annual checkup", "medical checkup", "диспансеризация", "медосмотр", "профосмотр", "медогляд", "профілактичний огляд", "vorsorgeuntersuchung", "gesundheitscheck", "chequeo médico", "revisión médica", "bilan de santé", "examen médical")),
    HealthPreset("eye-exam", "Eye exam", HealthKind.PROCEDURE, bodyPart = "eyes", synonyms = listOf("eye test", "vision test", "eye checkup", "проверка зрения", "осмотр у окулиста", "перевірка зору", "огляд в окуліста", "sehtest", "augenuntersuchung", "examen de la vista", "revisión ocular", "examen de la vue", "contrôle de la vue")),
    HealthPreset("hearing-test", "Hearing test", HealthKind.PROCEDURE, bodyPart = "ears", synonyms = listOf("audiometry", "проверка слуха", "аудиометрия", "перевірка слуху", "аудіометрія", "hörtest", "prueba de audición", "audiometría", "test auditif", "audiométrie")),
    HealthPreset("ear-cleaning", "Ear wax removal", HealthKind.PROCEDURE, bodyPart = "ears", synonyms = listOf("ear cleaning", "ear syringing", "earwax removal", "чистка ушей", "удаление серной пробки", "чистка вух", "видалення сірчаної пробки", "ohrenreinigung", "ohrenschmalzentfernung", "limpieza de oídos", "extracción de cerumen", "nettoyage des oreilles", "retrait du bouchon de cérumen")),
    HealthPreset("skin-check", "Skin check", HealthKind.PROCEDURE, bodyPart = "skin", synonyms = listOf("mole check", "skin exam", "осмотр родинок", "осмотр у дерматолога", "огляд родимок", "огляд у дерматолога", "hautkrebsvorsorge", "hautcheck", "revisión de lunares", "revisión dermatológica", "contrôle des grains de beauté", "examen de la peau")),
    HealthPreset("blood-test", "Blood test", HealthKind.PROCEDURE, synonyms = listOf("blood draw", "blood sample", "анализ крови", "забор крови", "аналіз крові", "забір крові", "blutabnahme", "blutentnahme", "análisis de sangre", "extracción de sangre", "prise de sang", "analyse de sang")),
    HealthPreset("ecg", "ECG", HealthKind.PROCEDURE, bodyPart = "heart", synonyms = listOf("ekg", "electrocardiogram", "экг", "электрокардиограмма", "екг", "електрокардіограма", "elektrokardiogramm", "electrocardiograma", "électrocardiogramme")),
    HealthPreset("mammogram", "Mammogram", HealthKind.PROCEDURE, bodyPart = "chest", tags = listOf("screening"), synonyms = listOf("mammography", "breast screening", "маммография", "мамографія", "mammographie", "mamografía")),
    HealthPreset("pap-smear", "Cervical screening (Pap smear)", HealthKind.PROCEDURE, tags = listOf("screening"), synonyms = listOf("pap smear", "pap test", "smear test", "cervical smear", "мазок на цитологию", "пап-тест", "мазок на цитологію", "pap-abstrich", "krebsabstrich", "citología", "papanicolau", "frottis", "frottis cervical")),
    HealthPreset("colonoscopy", "Colonoscopy", HealthKind.PROCEDURE, bodyPart = "abdomen", tags = listOf("screening"), synonyms = listOf("колоноскопия", "колоноскопія", "darmspiegelung", "koloskopie", "colonoscopia", "coloscopie")),
    HealthPreset("physiotherapy", "Physiotherapy session", HealthKind.PROCEDURE, synonyms = listOf("physio", "physiotherapy", "physical therapy", "физиотерапия", "лфк", "фізіотерапія", "physiotherapie", "krankengymnastik", "fisioterapia", "kinésithérapie", "kiné")),
    HealthPreset("massage", "Massage", HealthKind.PROCEDURE, bodyPart = "muscles", synonyms = listOf("massage therapy", "массаж", "масаж", "masaje")),
    HealthPreset("blood-donation", "Blood donation", HealthKind.PROCEDURE, synonyms = listOf("donated blood", "донорство крови", "сдача крови", "донорство крові", "здача крові", "blutspende", "donación de sangre", "don du sang")),
)

/** What a person is down with, from "something is wrong" to a named disease (presets.ts `ILLNESS_PRESETS`). */
val ILLNESS_PRESETS = listOf(
    HealthPreset("unwell", "Feeling unwell", HealthKind.ILLNESS, synonyms = listOf("sick", "ill", "unwell", "not feeling well", "malaise", "болею", "заболел", "заболела", "недомогание", "нездоровится", "хворію", "нездужання", "krank", "unwohlsein", "enfermo", "malestar", "malade")),
    HealthPreset("infection", "Infection", HealthKind.ILLNESS, synonyms = listOf("инфекция", "інфекція", "infektion", "infección")),
    HealthPreset("respiratory-infection", "Respiratory infection", HealthKind.ILLNESS, synonyms = listOf("uri", "urti", "chest infection", "орви", "орз", "грві", "atemwegsinfekt", "infección respiratoria", "infection respiratoire")),
    HealthPreset("cold-or-flu", "Cold or flu", HealthKind.ILLNESS, synonyms = listOf("cold/flu", "простуда или грипп", "застуда чи грип", "erkältung oder grippe", "resfriado o gripe", "rhume ou grippe")),
    HealthPreset("stomach-bug", "Stomach bug", HealthKind.ILLNESS, synonyms = listOf("tummy bug", "upset stomach", "кишечная инфекция", "расстройство желудка", "кишкова інфекція", "magen-darm", "magen-darm-infekt", "malestar estomacal")),
    HealthPreset("allergy", "Allergy flare-up", HealthKind.ILLNESS, synonyms = listOf("allergy", "allergies", "allergy flare", "аллергия", "алергія", "allergie", "alergia")),
    HealthPreset("common-cold", "Common cold", HealthKind.ILLNESS, synonyms = listOf("cold", "a cold", "простуда", "застуда", "erkältung", "resfriado", "catarro", "rhume")),
    HealthPreset("flu", "Flu", HealthKind.ILLNESS, synonyms = listOf("influenza", "the flu", "грипп", "грип", "grippe", "gripe")),
    HealthPreset("covid", "COVID-19", HealthKind.ILLNESS, synonyms = listOf("covid", "coronavirus", "sars-cov-2", "ковид", "коронавирус", "ковід", "коронавірус", "corona")),
    HealthPreset("tonsillitis", "Tonsillitis or strep throat", HealthKind.ILLNESS, synonyms = listOf("tonsillitis", "strep throat", "strep", "ангина", "тонзиллит", "ангіна", "тонзиліт", "mandelentzündung", "amigdalitis", "angine")),
    HealthPreset("sinusitis", "Sinusitis", HealthKind.ILLNESS, synonyms = listOf("sinus infection", "синусит", "гайморит", "nasennebenhöhlenentzündung", "sinusite")),
    HealthPreset("bronchitis", "Bronchitis", HealthKind.ILLNESS, synonyms = listOf("бронхит", "бронхіт", "bronquitis", "bronchite")),
    HealthPreset("pneumonia", "Pneumonia", HealthKind.ILLNESS, synonyms = listOf("пневмония", "воспаление лёгких", "пневмонія", "запалення легень", "lungenentzündung", "neumonía", "pneumonie")),
    HealthPreset("ear-infection", "Ear infection", HealthKind.ILLNESS, synonyms = listOf("otitis", "otitis media", "отит", "mittelohrentzündung", "otite")),
    HealthPreset("conjunctivitis", "Conjunctivitis", HealthKind.ILLNESS, synonyms = listOf("pink eye", "конъюнктивит", "кон'юнктивіт", "bindehautentzündung", "conjuntivitis", "conjonctivite")),
    HealthPreset("uti", "Urinary tract infection", HealthKind.ILLNESS, synonyms = listOf("uti", "cystitis", "bladder infection", "цистит", "blasenentzündung", "harnwegsinfekt", "cistitis", "infección de orina", "cystite")),
    HealthPreset("chickenpox", "Chickenpox", HealthKind.ILLNESS, synonyms = listOf("varicella", "ветрянка", "ветряная оспа", "вітрянка", "windpocken", "varicela", "varicelle")),
    HealthPreset("gastroenteritis", "Stomach flu (gastroenteritis)", HealthKind.ILLNESS, synonyms = listOf("stomach flu", "gastroenteritis", "gastro", "кишечный грипп", "гастроэнтерит", "ротавирус", "кишковий грип", "гастроентерит", "ротавірус", "magen-darm-grippe", "gastro-entérite")),
    HealthPreset("food-poisoning", "Food poisoning", HealthKind.ILLNESS, synonyms = listOf("пищевое отравление", "отравление", "харчове отруєння", "отруєння", "lebensmittelvergiftung", "intoxicación alimentaria", "intoxication alimentaire")),
    HealthPreset("hay-fever", "Hay fever", HealthKind.ILLNESS, synonyms = listOf("hayfever", "pollen allergy", "seasonal allergy", "поллиноз", "сенная лихорадка", "поліноз", "heuschnupfen", "fiebre del heno", "rhume des foins")),
)

/**
 * Everyday medicines, each under its active ingredient (presets.ts `MEDICATION_PRESETS`): that is
 * the title an entry is saved with; the brand names people know them by are synonyms.
 */
val MEDICATION_PRESETS = listOf(
    HealthPreset("paracetamol", "Paracetamol", HealthKind.MEDICATION, synonyms = listOf("acetaminophen", "apap", "tylenol", "panadol", "calpol", "efferalgan", "doliprane", "dafalgan", "ben-u-ron", "gelocatil", "apiretal", "tempra", "парацетамол", "панадол", "эффералган", "ефералган", "цефекон", "paracétamol")),
    HealthPreset("ibuprofen", "Ibuprofen", HealthKind.MEDICATION, synonyms = listOf("advil", "motrin", "nurofen", "brufen", "ibuprom", "dolormin", "espidifen", "dalsy", "ибупрофен", "нурофен", "ібупрофен", "ibuprofeno", "ibuprofène")),
    HealthPreset("aspirin", "Aspirin", HealthKind.MEDICATION, synonyms = listOf("acetylsalicylic acid", "asa", "aspirina", "aspirine", "aspégic", "аспирин", "ацетилсалициловая кислота", "упсарин упса", "аспірин", "ацетилсаліцилова кислота", "acetylsalicylsäure", "ácido acetilsalicílico", "acide acétylsalicylique")),
    HealthPreset("naproxen", "Naproxen", HealthKind.MEDICATION, synonyms = listOf("aleve", "naprosyn", "anaprox", "nalgesin", "antalgin", "напроксен", "налгезин", "naproxeno", "naproxène")),
    HealthPreset("diclofenac", "Diclofenac", HealthKind.MEDICATION, synonyms = listOf("voltaren", "voltarol", "voltarène", "cataflam", "диклофенак", "вольтарен", "ортофен", "диклак", "диклоберл", "diclofenaco", "diclofénac")),
    HealthPreset("metamizole", "Metamizole", HealthKind.MEDICATION, synonyms = listOf("dipyrone", "metamizol", "novalgin", "novaminsulfon", "nolotil", "analgin", "dipirona", "метамизол", "анальгин", "метамізол", "анальгін", "métamizole")),
    HealthPreset("cetirizine", "Cetirizine", HealthKind.MEDICATION, synonyms = listOf("zyrtec", "zirtec", "reactine", "цетиризин", "зиртек", "зіртек", "цетрин", "зодак", "cetirizin", "cetirizina", "cétirizine")),
    HealthPreset("loratadine", "Loratadine", HealthKind.MEDICATION, synonyms = listOf("claritin", "clarityn", "claritine", "clarityne", "лоратадин", "кларитин", "ломилан", "loratadin", "loratadina")),
    HealthPreset("fexofenadine", "Fexofenadine", HealthKind.MEDICATION, synonyms = listOf("allegra", "telfast", "фексофенадин", "телфаст", "аллегра", "фексадин", "fexofenadin", "fexofenadina", "fexofénadine")),
    HealthPreset("diphenhydramine", "Diphenhydramine", HealthKind.MEDICATION, synonyms = listOf("дифенгидрамин", "димедрол", "дифенгідрамін", "diphenhydramin", "difenhidramina", "diphénhydramine")),
    HealthPreset("omeprazole", "Omeprazole", HealthKind.MEDICATION, synonyms = listOf("prilosec", "losec", "mopral", "antra", "omep", "омепразол", "омез", "ультоп", "лосек", "omeprazol", "oméprazole")),
    HealthPreset("famotidine", "Famotidine", HealthKind.MEDICATION, synonyms = listOf("pepcid", "фамотидин", "квамател", "famotidin", "famotidina")),
    HealthPreset("loperamide", "Loperamide", HealthKind.MEDICATION, synonyms = listOf("imodium", "lopedium", "fortasec", "лоперамид", "имодиум", "лопедиум", "лоперамід", "імодіум", "loperamid", "loperamida", "lopéramide")),
    HealthPreset("simethicone", "Simethicone", HealthKind.MEDICATION, synonyms = listOf("simeticone", "gas-x", "mylicon", "infacol", "espumisan", "sab simplex", "lefax", "aero-red", "симетикон", "эспумизан", "еспумізан", "боботик", "саб симплекс", "simeticon", "simeticona", "siméticone")),
    HealthPreset("drotaverine", "Drotaverine", HealthKind.MEDICATION, synonyms = listOf("no-spa", "nospa", "no-shpa", "дротаверин", "но-шпа", "но шпа", "ношпа", "drotaverin", "drotaverina", "drotavérine")),
    HealthPreset("activated-charcoal", "Activated charcoal", HealthKind.MEDICATION, synonyms = listOf("charcoal", "charcoal tablets", "activated carbon", "активированный уголь", "уголь", "активоване вугілля", "вугілля", "aktivkohle", "kohletabletten", "carbón activado", "charbon actif", "charbon activé")),
    HealthPreset("oral-rehydration-salts", "Oral rehydration salts", HealthKind.MEDICATION, synonyms = listOf("ors", "oral rehydration solution", "rehydration salts", "electrolytes", "pedialyte", "dioralyte", "elotrans", "regidron", "регидрон", "регідрон", "elektrolyte", "suero oral", "sales de rehidratación oral", "sro")),
    HealthPreset("xylometazoline", "Xylometazoline", HealthKind.MEDICATION, synonyms = listOf("otrivin", "otrivine", "otriven", "olynth", "ксилометазолин", "ксилометазолін", "отривин", "галазолин", "ксимелин", "снуп", "xylometazolin", "xilometazolina", "xylométazoline")),
    HealthPreset("oxymetazoline", "Oxymetazoline", HealthKind.MEDICATION, synonyms = listOf("afrin", "nasivin", "respibien", "aturgyl", "оксиметазолин", "оксиметазолін", "називин", "назол", "oxymetazolin", "oximetazolina", "oxymétazoline")),
    HealthPreset("dextromethorphan", "Dextromethorphan", HealthKind.MEDICATION, synonyms = listOf("dxm", "delsym", "декстрометорфан", "dextrometorfano", "dextrométhorphane")),
    HealthPreset("guaifenesin", "Guaifenesin", HealthKind.MEDICATION, synonyms = listOf("guaiphenesin", "mucinex", "гвайфенезин", "guaifenesina", "guaïfénésine")),
    HealthPreset("ambroxol", "Ambroxol", HealthKind.MEDICATION, synonyms = listOf("mucosolvan", "lasolvan", "ambrobene", "mucosan", "амброксол", "лазолван", "амбробене")),
    HealthPreset("acetylcysteine", "Acetylcysteine", HealthKind.MEDICATION, synonyms = listOf("nac", "n-acetylcysteine", "acc", "fluimucil", "mucomyst", "ацетилцистеин", "ацц", "флуимуцил", "ацетилцистеїн", "acetylcystein", "acetilcisteína", "acétylcystéine")),
    HealthPreset("amoxicillin", "Amoxicillin", HealthKind.MEDICATION, synonyms = listOf("amoxil", "clamoxyl", "амоксициллин", "флемоксин", "флемоксин солютаб", "амосин", "оспамокс", "амоксицилін", "amoxicilina", "amoxicilline")),
    HealthPreset("salbutamol", "Salbutamol", HealthKind.MEDICATION, synonyms = listOf("albuterol", "ventolin", "ventoline", "proair", "proventil", "sultanol", "сальбутамол", "вентолин", "вентолін")),
    HealthPreset("hydrocortisone", "Hydrocortisone", HealthKind.MEDICATION, synonyms = listOf("hydrocortisone cream", "cortizone-10", "cortaid", "гидрокортизон", "гідрокортизон", "hydrocortison", "hidrocortisona")),
    HealthPreset("melatonin", "Melatonin", HealthKind.MEDICATION, synonyms = listOf("circadin", "мелатонин", "мелаксен", "мелатонін", "melatonina", "mélatonine")),
    HealthPreset("vitamin-d", "Vitamin D", HealthKind.MEDICATION, synonyms = listOf("vitamin d3", "d3", "cholecalciferol", "colecalciferol", "vigantol", "vigantoletten", "dekristol", "витамин d", "витамин д", "витамин d3", "холекальциферол", "аквадетрим", "вигантол", "вітамін d", "вітамін д", "vitamina d", "vitamine d")),
    HealthPreset("vitamin-c", "Vitamin C", HealthKind.MEDICATION, synonyms = listOf("ascorbic acid", "витамин c", "витамин с", "аскорбиновая кислота", "аскорбинка", "вітамін c", "вітамін с", "аскорбінова кислота", "ascorbinsäure", "vitamina c", "ácido ascórbico", "vitamine c", "acide ascorbique")),
    HealthPreset("iron", "Iron", HealthKind.MEDICATION, synonyms = listOf("iron supplement", "iron tablets", "ferrous sulfate", "ferrous sulphate", "ferrous fumarate", "tardyferon", "железо", "препарат железа", "залізо", "препарат заліза", "eisen", "eisentabletten", "hierro", "fer")),
    HealthPreset("magnesium", "Magnesium", HealthKind.MEDICATION, synonyms = listOf("magnesium supplement", "magnesium citrate", "магний", "магній", "magnesio", "magnésium")),
)

val EVENT_PRESETS = listOf(
    HealthPreset("took-medication", "Took medication", HealthKind.MEDICATION),
    HealthPreset("vaccination", "Vaccination", HealthKind.MEDICATION, tags = listOf("vaccine")),
    HealthPreset("doctor-visit", "Doctor visit", HealthKind.LETTER),
    HealthPreset("injury", "Injury", HealthKind.SYMPTOM, tags = listOf("injury"), synonyms = listOf("trauma", "травма", "ушиб", "verletzung", "lesión", "herida", "blessure")),
    HealthPreset("allergic-reaction", "Allergic reaction", HealthKind.SYMPTOM, tags = listOf("allergy"), synonyms = listOf("аллергическая реакция", "аллергия", "алергічна реакція", "алергія", "allergische reaktion", "reacción alérgica", "réaction allergique")),
    HealthPreset("fainting", "Fainting", HealthKind.SYMPTOM, bodyPart = "head", synonyms = listOf("fainted", "passed out", "syncope", "обморок", "потерял сознание", "потеряла сознание", "непритомність", "знепритомнів", "ohnmacht", "desmayo", "síncope", "évanouissement")),
)

private val ALL_PRESETS = MEASUREMENT_PRESETS + SYMPTOM_PRESETS + ILLNESS_PRESETS + PROCEDURE_PRESETS + MEDICATION_PRESETS + EVENT_PRESETS

fun findPreset(id: String): HealthPreset? = ALL_PRESETS.firstOrNull { it.id == id }

/** The ratings of how something was (sleep quality, mood): measurements with a 1–10 scale. */
val RATING_PRESETS = MEASUREMENT_PRESETS.filter { it.scale != null }

/** The lists a quick bar offers, by the kind of entry it saves. */
private val QUICK = mapOf(
    HealthKind.MEASUREMENT to MEASUREMENT_PRESETS,
    HealthKind.SYMPTOM to SYMPTOM_PRESETS,
    HealthKind.ILLNESS to ILLNESS_PRESETS,
    HealthKind.MEDICATION to MEDICATION_PRESETS,
    HealthKind.PROCEDURE to PROCEDURE_PRESETS,
)

/**
 * Presets of these kinds ordered for a quick bar (presets.ts `presetOrder`): the ones this person
 * has recorded before first, most recently used first, then the rest in list order; [entries]
 * newest first. An entry counts under any name it was saved with: "Cough", "кашель". [ratings] adds
 * the ratings after the kinds: how someone feels is asked for beside the symptoms.
 */
fun presetOrder(kinds: List<HealthKind>, entries: List<com.hearth.data.HealthEntry>, ratings: Boolean = false): List<HealthPreset> {
    val list = kinds.flatMap { QUICK.getValue(it) } + if (ratings) RATING_PRESETS else emptyList()
    val used = LinkedHashSet<HealthPreset>()
    for (e in entries) presetOf(e.kind, e.title)?.takeIf { it in list }?.let { used.add(it) }
    return used.toList() + list.filter { it !in used }
}

/** Presets that start an entry of this kind, in list order, for the chips above the form. */
fun presetsFor(kind: HealthKind): List<HealthPreset> = ALL_PRESETS.filter { it.kind == kind }

/** Suggestions for the body-part field (`BODY_PARTS` in frontend/src/types.ts); free text is accepted too. */
val BODY_PARTS = listOf(
    "head", "eyes", "ears", "nose", "mouth", "throat", "neck", "chest", "heart", "lungs", "abdomen",
    "stomach", "back", "lower back", "hips", "shoulders", "armpit", "arms", "elbows", "wrists", "hands",
    "fingers", "legs", "knees", "ankles", "feet", "skin", "joints", "muscles", "whole body",
)

private fun loose(x: String) = Normalizer.normalize(x, Normalizer.Form.NFKC).lowercase()
    .replace('’', '\'').replace('ʼ', '\'').replace('ё', 'е').replace(Regex("\\s+"), " ").trim()

/**
 * The preset a saved entry names: one of the same kind whose title or a synonym equals the entry's
 * title (presets.ts `presetOf`). Entries keep the English title they were saved with ("Headache"),
 * or whatever name the person typed ("головная боль"); this is how both show in the UI language.
 */
fun presetOf(kind: HealthKind, title: String): HealthPreset? {
    val n = loose(title)
    return ALL_PRESETS.firstOrNull { p -> p.kind == kind && (listOf(p.title) + p.synonyms).any { loose(it) == n } }
}

private fun names(p: HealthPreset, label: (HealthPreset) -> String) = (listOf(label(p), p.title) + p.synonyms).map(::loose)

/**
 * Presets whose shown name, English title or a synonym match what is being typed (presets.ts
 * `searchPresets`): the one it names exactly first, then names that start with it, then names with
 * a word that does, then names that contain it, each group in [order]. Empty text matches everything.
 */
fun searchPresets(order: List<HealthPreset>, text: String, label: (HealthPreset) -> String): List<HealthPreset> {
    val q = loose(text)
    if (q.isEmpty()) return order
    fun rank(p: HealthPreset): Int {
        val ns = names(p, label)
        return when {
            q in ns -> 0
            ns.any { it.startsWith(q) } -> 1
            ns.any { n -> n.split(Regex("[\\s(/-]+")).any { it.startsWith(q) } } -> 2
            ns.any { q in it } -> 3
            else -> 4
        }
    }
    return order.map { it to rank(it) }.filter { it.second < 4 }.sortedBy { it.second }.map { it.first }
}

/** The preset that typed text names exactly: its shown name, English title or a synonym. */
fun presetNamed(order: List<HealthPreset>, text: String, label: (HealthPreset) -> String): HealthPreset? {
    val q = loose(text)
    return if (q.isEmpty()) null else order.firstOrNull { q in names(it, label) }
}

/**
 * The other name typed text found a preset by, when the shown one does not have it (presets.ts
 * `foundBy`): "nuro" finds Ibuprofen by "nurofen". "" when the shown name matches or nothing is typed.
 */
fun foundBy(p: HealthPreset, text: String, label: (HealthPreset) -> String): String {
    val q = loose(text)
    if (q.isEmpty() || q in loose(label(p))) return ""
    return p.synonyms.firstOrNull { loose(it).startsWith(q) } ?: p.synonyms.firstOrNull { q in loose(it) } ?: ""
}

/** A step of a rating as the picker names it (presets.ts `scaleStep`): "7/10", with what the ends mean on 1 and 10. */
fun scaleStep(scale: Pair<String, String>, n: Int, outOfTen: (Int) -> String, t: (String) -> String): String {
    val end = when (n) { 1 -> scale.first; 10 -> scale.second; else -> return outOfTen(n) }
    return "${outOfTen(n)} · ${t("scale.$end")}"
}

/** An entry's title as the screen shows it: the preset's name in the UI language, else as saved. */
fun entryTitle(e: com.hearth.data.HealthEntry, t: (String) -> String): String =
    presetOf(e.kind, e.title)?.let { t("preset.${it.id}") } ?: e.title
