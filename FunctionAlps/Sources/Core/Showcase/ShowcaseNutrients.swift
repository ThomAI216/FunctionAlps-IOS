#if DEBUG
import Foundation

/// The showcase's nutrients: the database's own names, units and references with SAMPLE amounts for an ordinary day, in the shape
/// `member_nutrients` sends. A meal is two fifths of it.
enum ShowcaseNutrients {
    static func payload(meal: String?) -> NutrientPayload {
        let french = TodayFocus.locale() == "fr", part = meal == nil ? 1 : 0.4
        let lines = rows.split(separator: "\n").compactMap { row($0, french: french, part: part) }
        let groups = Self.groups.enumerated().map { index, group in
            let own = lines.filter { $0.group == group.code }.map(\.line)
            let known = own.filter { $0.amount != nil }.count
            return NutrientPayload.Group(code: group.code, rank: index + 1, tint: group.tint, name: french ? group.fr : group.en,
                                         coverage: .init(withData: known, total: own.count, percent: own.isEmpty ? 0 : known * 100 / own.count, scored: 0, referencePercent: nil), nutrients: own)
        }
        func line(_ key: String) -> NutrientPayload.Line? { lines.first { $0.line.key == key }?.line }
        return NutrientPayload(scope: meal == nil ? "day" : "meal", mealId: meal, day: nil, locale: french ? "fr" : "en", meals: 3, analysedMeals: 3, keysWithData: 112,
                               score: .init(percent: meal == nil ? 74 : 46, included: 18, total: 21, sex: "female"), measured: .init(measured: 29, tracked: 34),
                               omega: .init(omega3G: line("omega3_total_g"), omega6G: line("omega6_total_g"), ratio: line("omega6_omega3_ratio"), epaDhaMg: line("epa_dha_mg")), groups: groups)
    }

    static var catalogue: NutrientTextCatalogue {
        let french = TodayFocus.locale() == "fr"
        let entries = rows.split(separator: "\n").compactMap { row($0, french: french, part: 1) }.map { group, line in
            NutrientTextCatalogue.Entry(key: line.key, group: group, unit: line.unit, order: line.order, computed: line.computed, name: line.name,
                                        about: about[line.key].map { french ? $0.fr : $0.en }, aboutSource: nil, library: nil)
        }
        return NutrientTextCatalogue(locale: french ? "fr" : "en", groups: [], nutrients: entries)
    }

    private static func row(_ text: Substring, french: Bool, part: Double) -> (group: String, line: NutrientPayload.Line)? {
        let bits = text.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard bits.count == 9 else { return nil }
        let amount = Double(bits[7]).map { bits[2] == "ratio" ? $0 : $0 * part }
        let words = bits[8].split(separator: " ").map(String.init)
        let reference = words.count == 3 ? Double(words[1]).map {
            NutrientPayload.Reference(amount: $0, amountMax: nil, unit: bits[2], kind: words[0], basis: "reference_intake", setCode: words[2], sex: "female", lifeStage: "adult", citation: nil, note: nil)
        } : nil
        let percent = amount.flatMap { amount in reference.map { Int((amount / $0.amount * 100).rounded()) } }
        return (bits[1], NutrientPayload.Line(key: bits[0], name: french ? bits[6] : bits[5], unit: bits[2], order: Int(bits[3]) ?? 0, computed: bits[4] == "c", amount: amount, noData: amount == nil,
                                              from: amount == nil ? nil : "stored", percent: percent, reference: reference, presence: amount == nil ? "no_data" : "measured", mealsWithValue: nil, hasText: true))
    }

    private static let groups: [(code: String, tint: String, en: String, fr: String)] = [
        ("vitamin", "vitamins", "Vitamins", "Vitamines"), ("mineral", "minerals", "Minerals", "Minéraux"), ("amino_acid", "aminoAcids", "Amino acids", "Acides aminés"),
        ("fatty_acid", "fattyAcids", "Fatty acids", "Acides gras"), ("carotenoid", "carotenoids", "Carotenoids", "Caroténoïdes"), ("other", "compounds", "Other compounds", "Autres composés"),
        ("carbohydrate", "carbs", "Carbohydrates", "Glucides"), ("fat_class", "fat", "Fats", "Lipides"), ("fibre", "fibre", "Fibre", "Fibres"),
        ("energy_macro", "kcal", "Energy and macros", "Énergie et macros"), ("omega_metric", "omega", "Omega balance", "Équilibre oméga"),
    ]

    private static let about: [String: (en: String, fr: String)] = [
        "tryptophan_g": ("An essential amino acid of protein foods; the body also uses it to make serotonin and, in small part, niacin.", "Un acide aminé essentiel des aliments protéinés ; le corps s'en sert aussi pour fabriquer la sérotonine et, en petite part, la niacine."),
        "leucine_g": ("The most abundant of the three branched-chain essential amino acids in food, from meat, dairy, eggs, soya and pulses.", "Le plus abondant des trois acides aminés essentiels à chaîne ramifiée dans l'alimentation : viande, produits laitiers, oeufs, soja, légumineuses."),
        "beta_carotene_mcg": ("The orange pigment of carrots, sweet potato and dark leafy greens; the body converts part of it into vitamin A.", "Le pigment orange des carottes, de la patate douce et des légumes-feuilles foncés ; le corps en transforme une part en vitamine A."),
        "caffeine_mg": ("The stimulant of coffee, tea, cocoa, maté and cola drinks; the liver clears it over several hours.", "Le stimulant du café, du thé, du cacao, du maté et des colas ; le foie l'élimine en plusieurs heures."),
    ]

    // key | group | unit | order | computed | English | French | the day's amount, empty = no data | reference
    private static let rows = """
    energy_kcal|energy_macro|kcal|1||Energy|Énergie|1640|
    energy_kj|energy_macro|kj|2||Energy (kJ)|Énergie (kJ)|6860|
    water_g|energy_macro|g|3||Water|Eau|1480|
    protein_g|energy_macro|g|4||Protein|Protéines|82|
    fat_g|energy_macro|g|5||Total fat|Lipides totaux|71|
    carbs_g|energy_macro|g|6||Carbohydrate|Glucides|158|
    ash_g|energy_macro|g|7||Ash|Cendres|17|
    fiber_g|fibre|g|8||Dietary fibre, total|Fibres alimentaires, total|27|AI 25 efsa_drv_2017
    fiber_soluble_g|fibre|g|9||Dietary fibre, soluble|Fibres solubles|8.4|
    fiber_insoluble_g|fibre|g|10||Dietary fibre, insoluble|Fibres insolubles|18.6|
    sugar_g|carbohydrate|g|11||Sugars, total|Sucres, total|46|
    glucose_g|carbohydrate|g|12||Glucose|Glucose|9.2|
    fructose_g|carbohydrate|g|13||Fructose|Fructose|11.4|
    sucrose_g|carbohydrate|g|14||Sucrose|Saccharose|17|
    lactose_g|carbohydrate|g|15||Lactose|Lactose|6.1|
    maltose_g|carbohydrate|g|16||Maltose|Maltose|1.3|
    galactose_g|carbohydrate|g|17||Galactose|Galactose|0.4|
    starch_g|carbohydrate|g|18||Starch|Amidon|74|
    polyols_g|carbohydrate|g|19||Polyols|Polyols|1.8|
    organic_acids_g|carbohydrate|g|20||Organic acids|Acides organiques|2.6|
    saturated_fat_g|fat_class|g|21||Saturated fat (SFA)|Acides gras saturés (AGS)|19|
    mufa_g|fat_class|g|22||Monounsaturated fat (MUFA)|Acides gras mono-insaturés (AGMI)|31|
    pufa_g|fat_class|g|23||Polyunsaturated fat (PUFA)|Acides gras polyinsaturés (AGPI)|14|
    trans_fat_g|fat_class|g|24||Trans fat, total|Acides gras trans, total|0.4|
    cholesterol_mg|fat_class|mg|25||Cholesterol|Cholestérol|248|
    phytosterols_mg|fat_class|mg|26||Phytosterols|Phytostérols|182|
    sfa_4_0_g|fatty_acid|g|27||SFA 4:0 (butyric)|AGS 4:0 (butyrique)|0.3|
    sfa_6_0_g|fatty_acid|g|28||SFA 6:0 (caproic)|AGS 6:0 (caproïque)|0.2|
    sfa_8_0_g|fatty_acid|g|29||SFA 8:0 (caprylic)|AGS 8:0 (caprylique)|0.2|
    sfa_10_0_g|fatty_acid|g|30||SFA 10:0 (capric)|AGS 10:0 (caprique)|0.4|
    sfa_12_0_g|fatty_acid|g|31||SFA 12:0 (lauric)|AGS 12:0 (laurique)|0.6|
    sfa_14_0_g|fatty_acid|g|32||SFA 14:0 (myristic)|AGS 14:0 (myristique)|1.6|
    sfa_16_0_g|fatty_acid|g|33||SFA 16:0 (palmitic)|AGS 16:0 (palmitique)|11|
    sfa_18_0_g|fatty_acid|g|34||SFA 18:0 (stearic)|AGS 18:0 (stéarique)|4.1|
    sfa_15_0_g|fatty_acid|g|35||SFA 15:0|AGS 15:0|0.1|
    sfa_17_0_g|fatty_acid|g|36||SFA 17:0|AGS 17:0|0.1|
    sfa_20_0_g|fatty_acid|g|37||SFA 20:0 (arachidic)|AGS 20:0 (arachidique)|0.2|
    sfa_22_0_g|fatty_acid|g|38||SFA 22:0 (behenic)|AGS 22:0 (béhénique)|0.1|
    sfa_24_0_g|fatty_acid|g|39||SFA 24:0 (lignoceric)|AGS 24:0 (lignocérique)|0|
    mufa_16_1_g|fatty_acid|g|40||MUFA 16:1 (palmitoleic)|AGMI 16:1 (palmitoléique)|1.2|
    mufa_18_1_g|fatty_acid|g|41||MUFA 18:1 (oleic and isomers)|AGMI 18:1 (oléique et isomères)|29|
    mufa_20_1_g|fatty_acid|g|42||MUFA 20:1|AGMI 20:1|0.5|
    mufa_22_1_g|fatty_acid|g|43||MUFA 22:1|AGMI 22:1|0|
    la_g|fatty_acid|g|44||Linoleic acid 18:2 n-6 (LA)|Acide linoléique 18:2 n-6 (AL)|10.4|AI 12 us_dri
    ala_g|fatty_acid|g|45||Alpha-linolenic acid 18:3 n-3 (ALA)|Acide alpha-linolénique 18:3 n-3 (ALA)|1.9|AI 1.1 us_dri
    fa_18_3_g|fatty_acid|g|46||Fatty acid 18:3, undifferentiated|Acide gras 18:3, non différencié||
    gla_g|fatty_acid|g|47||Gamma-linolenic acid 18:3 n-6|Acide gamma-linolénique 18:3 n-6|0|
    sda_g|fatty_acid|g|48||Stearidonic acid 18:4|Acide stéaridonique 18:4||
    dgla_g|fatty_acid|g|49||Dihomo-gamma-linolenic acid 20:3|Acide dihomo-gamma-linolénique 20:3||
    ara_g|fatty_acid|g|50||Arachidonic acid 20:4 n-6 (ARA)|Acide arachidonique 20:4 n-6 (ARA)|0.1|
    epa_g|fatty_acid|g|51||EPA 20:5 n-3|EPA 20:5 n-3|0.21|
    dpa_g|fatty_acid|g|52||DPA 22:5 n-3|DPA 22:5 n-3|0.06|
    dha_g|fatty_acid|g|53||DHA 22:6 n-3|DHA 22:6 n-3|0.44|
    cla_g|fatty_acid|g|54||Conjugated linoleic acids (CLA)|Acides linoléiques conjugués (ALC)|0.05|
    tfa_18_1_g|fatty_acid|g|55||Trans 18:1|Trans 18:1|0.3|
    vitamin_a_mcg|vitamin|mcg|56||Vitamin A (RAE)|Vitamine A (EAR)|612|RDA 700 us_dri
    retinol_mcg|vitamin|mcg|57||Retinol|Rétinol|214|
    vitamin_d_mcg|vitamin|mcg|58||Vitamin D (D2 + D3)|Vitamine D (D2 + D3)|8.6|AI 15 efsa_drv_2017
    vitamin_d2_mcg|vitamin|mcg|59||Vitamin D2|Vitamine D2|0|
    vitamin_d3_mcg|vitamin|mcg|60||Vitamin D3|Vitamine D3|8.6|
    vitamin_e_mg|vitamin|mg|61||Vitamin E (alpha-tocopherol)|Vitamine E (alpha-tocophérol)|9.8|AI 11 efsa_drv_2017
    tocopherol_beta_mg|vitamin|mg|62||Tocopherol, beta|Tocophérol bêta|0.3|
    tocopherol_gamma_mg|vitamin|mg|63||Tocopherol, gamma|Tocophérol gamma|4.1|
    tocopherol_delta_mg|vitamin|mg|64||Tocopherol, delta|Tocophérol delta|0.6|
    tocotrienol_alpha_mg|vitamin|mg|65||Tocotrienol, alpha|Tocotriénol alpha||
    tocotrienol_beta_mg|vitamin|mg|66||Tocotrienol, beta|Tocotriénol bêta||
    tocotrienol_gamma_mg|vitamin|mg|67||Tocotrienol, gamma|Tocotriénol gamma||
    tocotrienol_delta_mg|vitamin|mg|68||Tocotrienol, delta|Tocotriénol delta||
    vitamin_k_mcg|vitamin|mcg|69||Vitamin K1 (phylloquinone)|Vitamine K1 (phylloquinone)|118|AI 70 efsa_drv_2017
    vitamin_k2_mcg|vitamin|mcg|70||Vitamin K2 (menaquinone-4)|Vitamine K2 (ménaquinone-4)||
    dihydro_k1_mcg|vitamin|mcg|71||Dihydrophylloquinone|Dihydrophylloquinone||
    vitamin_c_mg|vitamin|mg|72||Vitamin C|Vitamine C|104|PRI 95 efsa_drv_2017
    thiamin_mg|vitamin|mg|73||Thiamin (B1)|Thiamine (B1)|1|RDA 1.1 us_dri
    riboflavin_mg|vitamin|mg|74||Riboflavin (B2)|Riboflavine (B2)|1.4|PRI 1.6 efsa_drv_2017
    niacin_mg|vitamin|mg|75||Niacin (B3)|Niacine (B3)|17|RDA 14 us_dri
    pantothenic_mg|vitamin|mg|76||Pantothenic acid (B5)|Acide pantothénique (B5)|4.6|AI 5 efsa_drv_2017
    b6_mg|vitamin|mg|77||Vitamin B6|Vitamine B6|1.7|PRI 1.6 efsa_drv_2017
    biotin_mcg|vitamin|mcg|78||Biotin (B7)|Biotine (B7)||AI 40 efsa_drv_2017
    folate_mcg|vitamin|mcg|79||Folate, total|Folates, total|352|
    food_folate_mcg|vitamin|mcg|80||Folate, food|Folates alimentaires|338|
    folic_acid_mcg|vitamin|mcg|81||Folic acid|Acide folique|14|
    folate_dfe_mcg|vitamin|mcg|82||Folate, DFE|Folates, EFA|362|PRI 330 efsa_drv_2017
    b12_mcg|vitamin|mcg|83||Vitamin B12|Vitamine B12|4.9|AI 4 efsa_drv_2017
    calcium_mg|mineral|mg|84||Calcium|Calcium|812|PRI 950 efsa_drv_2017
    iron_mg|mineral|mg|85||Iron|Fer|11.6|PRI 16 efsa_drv_2017
    magnesium_mg|mineral|mg|86||Magnesium|Magnésium|318|AI 300 efsa_drv_2017
    phosphorus_mg|mineral|mg|87||Phosphorus|Phosphore|1240|AI 550 efsa_drv_2017
    potassium_mg|mineral|mg|88||Potassium|Potassium|3180|AI 3500 efsa_drv_2017
    sodium_mg|mineral|mg|89||Sodium|Sodium|1890|SAI 2000 efsa_sodium_2019
    zinc_mg|mineral|mg|90||Zinc|Zinc|8.8|PRI 9.3 efsa_drv_2017
    copper_mg|mineral|mg|91||Copper|Cuivre|1.4|AI 1.3 efsa_drv_2017
    manganese_mg|mineral|mg|92||Manganese|Manganèse|3.6|AI 3 efsa_drv_2017
    selenium_mcg|mineral|mcg|93||Selenium|Sélénium|64|AI 70 efsa_drv_2017
    iodine_mcg|mineral|mcg|94||Iodine|Iode|92|AI 150 efsa_drv_2017
    chloride_mg|mineral|mg|95||Chloride|Chlorure|2600|AI 3100 efsa_chloride_2019
    molybdenum_mcg|mineral|mcg|96||Molybdenum|Molybdène|71|AI 65 efsa_drv_2017
    fluoride_mcg|mineral|mcg|97||Fluoride|Fluorure||AI 2900 efsa_drv_2017
    chromium_mcg|mineral|mcg|98||Chromium|Chrome||AI 25 us_dri
    sulfur_mg|mineral|mg|99||Sulfur|Soufre||
    boron_mcg|mineral|mcg|100||Boron|Bore||
    nickel_mcg|mineral|mcg|101||Nickel|Nickel||
    cobalt_mcg|mineral|mcg|102||Cobalt|Cobalt||
    tryptophan_g|amino_acid|g|103||Tryptophan|Tryptophane|0.94|
    threonine_g|amino_acid|g|104||Threonine|Thréonine|3.1|
    isoleucine_g|amino_acid|g|105||Isoleucine|Isoleucine|3.6|
    leucine_g|amino_acid|g|106||Leucine|Leucine|6.4|
    lysine_g|amino_acid|g|107||Lysine|Lysine|5.7|
    methionine_g|amino_acid|g|108||Methionine|Méthionine|1.8|
    cystine_g|amino_acid|g|109||Cystine|Cystine|1.1|
    phenylalanine_g|amino_acid|g|110||Phenylalanine|Phénylalanine|3.6|
    tyrosine_g|amino_acid|g|111||Tyrosine|Tyrosine|2.8|
    valine_g|amino_acid|g|112||Valine|Valine|4.2|
    arginine_g|amino_acid|g|113||Arginine|Arginine|4.9|
    histidine_g|amino_acid|g|114||Histidine|Histidine|2.2|
    alanine_g|amino_acid|g|115||Alanine|Alanine|4|
    aspartic_acid_g|amino_acid|g|116||Aspartic acid|Acide aspartique|7.6|
    glutamic_acid_g|amino_acid|g|117||Glutamic acid|Acide glutamique|15.1|
    glycine_g|amino_acid|g|118||Glycine|Glycine|3.4|
    proline_g|amino_acid|g|119||Proline|Proline|4.7|
    serine_g|amino_acid|g|120||Serine|Sérine|3.8|
    hydroxyproline_g|amino_acid|g|121||Hydroxyproline|Hydroxyproline||
    glutamine_g|amino_acid|g|122||Glutamine|Glutamine||
    beta_carotene_mcg|carotenoid|mcg|123||Beta-carotene|Bêta-carotène|4180|
    alpha_carotene_mcg|carotenoid|mcg|124||Alpha-carotene|Alpha-carotène|860|
    beta_cryptoxanthin_mcg|carotenoid|mcg|125||Beta-cryptoxanthin|Bêta-cryptoxanthine|96|
    lycopene_mcg|carotenoid|mcg|126||Lycopene|Lycopène|2740|
    lutein_zeaxanthin_mcg|carotenoid|mcg|127||Lutein + zeaxanthin|Lutéine + zéaxanthine|3120|
    lutein_mcg|carotenoid|mcg|128||Lutein|Lutéine||
    zeaxanthin_mcg|carotenoid|mcg|129||Zeaxanthin|Zéaxanthine||
    choline_mg|other|mg|130||Choline, total|Choline, total|342|AI 400 efsa_drv_2017
    betaine_mg|other|mg|131||Betaine|Bétaïne|128|
    caffeine_mg|other|mg|132||Caffeine|Caféine|165|
    theobromine_mg|other|mg|133||Theobromine|Théobromine|38|
    alcohol_g|other|g|134||Alcohol (ethanol)|Alcool (éthanol)|0|
    omega3_total_g|omega_metric|g|135|c|Omega-3 total|Oméga-3 total|2.6|
    omega6_total_g|omega_metric|g|136|c|Omega-6 total|Oméga-6 total|10.5|
    omega6_omega3_ratio|omega_metric|ratio|137|c|Omega-6 : omega-3 ratio|Rapport oméga-6 / oméga-3|4|
    epa_dha_mg|omega_metric|mg|138|c|EPA + DHA|EPA + DHA|650|AI 250 efsa_drv_2017
    epa_dha_dpa_mg|omega_metric|mg|139|c|EPA + DHA + DPA|EPA + DHA + DPA|710|
    vitamin_a_re_mcg|vitamin|mcg|140|c|Vitamin A (retinol equivalents)|Vitamine A (équivalents rétinol)|720|PRI 650 efsa_drv_2017
    ara_epa_ratio|omega_metric|ratio|141|c|ARA : EPA ratio|Rapport ARA / EPA|0.5|
    """
}
#endif
