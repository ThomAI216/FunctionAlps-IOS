"""Applies the food additions to the live texts (v13/v8) and to the November revision, same words in both."""
import sys, os
S='/tmp/claude-0/s/967314254587/scratchpad'; R=S+'/wt/integ/docs/legal'
EN_NEW = [
 ("Drinks","what you drink and when: water, coffee and tea, soft drinks and alcohol, with an estimate of the caffeine, sugar or alcohol in them."),
 ("Supplements","the ones you take, the times you say you took them, and the text and barcode of their label. When you photograph a label, your phone reads it: the photograph stays on your phone, and only the text and the barcode are sent to us."),
 ("Kitchen, groceries and recipes","what you say you have at home, your shopping lists and what you paid if you enter it, the recipes you keep, and the recipes you add yourself."),
 ("The shape of your week","the usual times of your meals, sleep, work and training, your cooking habits and your food budget, if you choose to give them."),
 ("How a meal went","what you tell us about your energy, focus and digestion after eating."),
]
FR_NEW = [
 ("Boissons","ce que vous buvez et à quelle heure : eau, café et thé, boissons sucrées et alcool, avec une estimation de la caféine, du sucre ou de l’alcool qu’elles contiennent."),
 ("Compléments","ceux que vous prenez, les heures auxquelles vous dites les avoir pris, ainsi que le texte et le code-barres de leur étiquette. Lorsque vous photographiez une étiquette, c’est votre téléphone qui la lit : la photo reste sur votre téléphone, et seuls le texte et le code-barres nous sont transmis."),
 ("Cuisine, courses et recettes","ce que vous dites avoir chez vous, vos listes de courses et ce que vous avez payé si vous l’indiquez, les recettes que vous gardez et celles que vous ajoutez vous-même."),
 ("Le rythme de votre semaine","les heures habituelles de vos repas, de votre sommeil, de votre travail et de vos entraînements, vos habitudes de cuisine et votre budget alimentaire, si vous choisissez de les indiquer."),
 ("Comment un repas s’est passé","ce que vous nous dites de votre énergie, de votre concentration et de votre digestion après avoir mangé."),
]
EN_SEC = """### {N}. Fridge, recipe and supplement photos: exactly what is sent

**A photo of your fridge, your cupboard or a recipe.** This is optional, and the app asks for your agreement, separately, before the first one. If you agree, our servers send OpenAI, in the United States, the photo or photos (three at most), your language and our reading instructions. No name, no email address, no account identifier and nothing else from your record goes with them. OpenAI returns a list of foods, or the text of the recipe. You check it, and we keep only what you save. We never store the photo. Everything visible in a photo is sent, so please leave out people, letters and medicines. You can withdraw your agreement at any time in Privacy & Data; you can then still type or say what you have.

**A supplement.** Your phone reads the label itself, and the photo does not leave it. To find the product, our servers look up its name or its barcode in public product databases: Open Food Facts, in France, and the label database of the National Institutes of Health, in the United States. If neither knows it, its name, brand or barcode can be searched on the web by an AI service of Anthropic, in the United States. These services receive the name of a product, as anyone could type it into a search engine. They never receive who is asking, your photo, the rest of the label, or anything about your health. What is found joins our product list without any link to you, and a person on our team checks it.

"""
FR_SEC = """### {N}. Photos de frigo, de recettes et de compléments : ce qui est transmis exactement

**Une photo de votre frigo, de votre placard ou d’une recette.** C’est facultatif, et l’application vous demande votre accord, séparément, avant la première. Si vous acceptez, nos serveurs envoient à OpenAI, aux États-Unis, la ou les photos (trois au plus), votre langue et nos instructions de lecture. Aucun nom, aucune adresse électronique, aucun identifiant de compte et rien d’autre de votre dossier ne les accompagne. OpenAI renvoie une liste d’aliments, ou le texte de la recette. Vous la vérifiez, et nous ne gardons que ce que vous enregistrez. Nous ne conservons jamais la photo. Tout ce qui est visible sur une photo est transmis : évitez donc les personnes, le courrier et les médicaments. Vous pouvez retirer votre accord à tout moment dans Confidentialité et données ; vous pourrez toujours écrire ou dire ce que vous avez.

**Un complément.** Votre téléphone lit lui-même l’étiquette, et la photo ne le quitte pas. Pour retrouver le produit, nos serveurs cherchent son nom ou son code-barres dans des bases publiques de produits : Open Food Facts, en France, et la base d’étiquettes des National Institutes of Health, aux États-Unis. Si aucune ne le connaît, son nom, sa marque ou son code-barres peuvent être recherchés sur le web par un service d’IA d’Anthropic, aux États-Unis. Ces services reçoivent le nom d’un produit, comme n’importe qui pourrait le taper dans un moteur de recherche. Ils ne reçoivent jamais l’identité de la personne qui cherche, ni votre photo, ni le reste de l’étiquette, ni rien sur votre santé. Ce qui est trouvé rejoint notre liste de produits sans aucun lien avec vous, et une personne de notre équipe le vérifie.

"""
def once(s,a,b):
    assert s.count(a)==1,(s.count(a),a[:90]); return s.replace(a,b)
def after_line(s,starts,new):
    L=s.split('\n'); i=[k for k,l in enumerate(L) if any(l.startswith(x) for x in starts)]
    assert len(i)==1,(starts,i); L[i[0]+1:i[0]+1]=new; return '\n'.join(L)
def on_line(s,starts,fn):
    L=s.split('\n'); i=[k for k,l in enumerate(L) if any(l.startswith(x) for x in starts)]
    assert len(i)==1,(starts,i); n=fn(L[i[0]]); assert n!=L[i[0]]; L[i[0]]=n; return '\n'.join(L)
def privacy(s,loc,live):
    N='8b' if live else '8c'; en=loc=='en'
    sep=' — ' if live else (': ' if en else ' : ')
    new=[f"- {a}{sep}{b}" for a,b in (EN_NEW if en else FR_NEW)]
    if en:
        s=once(s," Everything else is analysed by Infomaniak,",f" If you agree to it, the photo of your fridge or of a recipe is read by OpenAI too (see section {N}). Everything else about you is analysed by Infomaniak,")
        s=after_line(s,["- Meal data"],new)
        s=once(s,"### 9. Voice recordings",EN_SEC.replace('{N}',N)+"### 9. Voice recordings")
        s=once(s,"Access is limited to those who need it for your care","This covers the whole food part of the app: your meals, your drinks (coffee and alcohol included), your supplements and when you take them, your kitchen, groceries and recipes, your week, and how a meal went. Access is limited to those who need it for your care")
        s=on_line(s,["- OpenAI"],lambda l:l.replace(". United States.",f"; and, only if you agree to it, reading the photo of your fridge or of a recipe (section {N}). United States.",1))
        s=after_line(s,["- OpenAI"],[f"- Anthropic{sep}searching the web for a supplement we do not know yet, from its name, brand or barcode, without anything about you (section {N}). United States."])
        a="with one exception: your meal photographs and meal descriptions are sent to OpenAI in the United States to identify the foods, under"
        s=once(s,a,"with one exception: your meal photographs and meal descriptions and, if you agree to it, the photo of your fridge or of a recipe are sent to OpenAI in the United States, under")
        s=on_line(s,["- Meals, check-ins, symptoms and supplements"],lambda l:l.replace("Meals, check-ins, symptoms and supplements","Meals, drinks, check-ins, symptoms, supplements, kitchen, groceries, recipes and your week"))
        s=after_line(s,["- Voice recordings — the audio is retained","- Voice recordings: the audio is retained"],[f"- Photos of your fridge or of a recipe{sep}not kept by us. OpenAI may keep them for up to 30 days to detect abuse, then deletes them. A photo of a supplement label stays on your phone."])
    else:
        s=once(s," Tout le reste est analysé par Infomaniak,",f" Si vous l’acceptez, la photo de votre frigo ou d’une recette est également lue par OpenAI (voir la section {N}). Tout le reste vous concernant est analysé par Infomaniak,")
        s=after_line(s,["- Données de repas"],new)
        h=[l for l in s.split('\n') if l.startswith('### 9. ')]; assert len(h)==1
        s=once(s,h[0],FR_SEC.replace('{N}',N)+h[0])
        s=once(s,"L’accès est limité aux personnes qui en ont besoin","Cela couvre toute la partie alimentation de l’application : vos repas, vos boissons (café et alcool compris), vos compléments et les heures où vous les prenez, votre cuisine, vos courses et vos recettes, votre semaine, et la façon dont un repas s’est passé. L’accès est limité aux personnes qui en ont besoin")
        s=on_line(s,["- OpenAI"],lambda l:l.replace(". États-Unis.",f" ; et, uniquement si vous l’acceptez, lecture de la photo de votre frigo ou d’une recette (section {N}). États-Unis.",1))
        s=after_line(s,["- OpenAI"],[f"- Anthropic{sep}recherche sur le web d’un complément que nous ne connaissons pas encore, à partir de son nom, de sa marque ou de son code-barres, sans rien qui vous concerne (section {N}). États-Unis."])
        s=once(s,"les photos et descriptions de vos repas sont transmises à OpenAI, aux États-Unis, pour identifier les aliments, avec les garanties","les photos et descriptions de vos repas et, si vous l’acceptez, la photo de votre frigo ou d’une recette sont transmises à OpenAI, aux États-Unis, avec les garanties")
        s=on_line(s,["- Repas, bilans, symptômes et compléments"],lambda l:l.replace("Repas, bilans, symptômes et compléments","Repas, boissons, bilans, symptômes, compléments, cuisine, courses, recettes et votre semaine"))
        s=after_line(s,["- Enregistrements vocaux — l’audio n","- Enregistrements vocaux : l’audio n"],[f"- Photos de votre frigo ou d’une recette{sep}nous ne les conservons pas. OpenAI peut les garder jusqu’à 30 jours pour détecter les abus, puis les supprime. La photo d’une étiquette de complément reste sur votre téléphone."])
    return s
def ai(s,loc,live):
    N='8b' if live else '8c'
    if loc=='en':
        s=after_line(s,["- Converts voice input"],["- Reads a photo of your fridge, your cupboard or a recipe into a list you check, if you agree to it.","- Looks for a supplement on the web when no product database knows it. Its best moment and its effect are shown to you only once a person on our team has approved them.","- Answers your questions about your food day, plans menus and suggests actions, from what you logged. It never diagnoses, prescribes or tells you how much of a supplement to take."])
        s=once(s,"runs on OpenAI, in the United States. Everything else runs on","runs on OpenAI, in the United States, and so does reading a photo of your fridge or of a recipe, if you agree to it. Searching the web for an unknown supplement runs on Anthropic, in the United States, from the product’s name, brand or barcode only. Everything else runs on")
        s=once(s," Both process your data strictly"," All of them process what they receive strictly")
        s=once(s,"sent to OpenAI to identify the foods, your health data",f"sent to OpenAI to identify the foods, and the kitchen and recipe photos you agreed to send (Privacy Policy, section {N}), your health data")
    else:
        s=after_line(s,["- Elle convertit la saisie vocale"],["- Elle lit une photo de votre frigo, de votre placard ou d’une recette et en fait une liste que vous vérifiez, si vous l’acceptez.","- Elle cherche un complément sur le web lorsqu’aucune base de produits ne le connaît. Son meilleur moment et son effet ne vous sont montrés qu’une fois approuvés par une personne de notre équipe.","- Elle répond à vos questions sur votre journée alimentaire, prépare des menus et propose des actions, à partir de ce que vous avez enregistré. Elle ne pose jamais de diagnostic, ne prescrit rien et ne vous dit jamais quelle quantité d’un complément prendre."])
        s=once(s,"s’exécute chez OpenAI, aux États-Unis. Tout le reste s’exécute","s’exécute chez OpenAI, aux États-Unis, tout comme la lecture d’une photo de votre frigo ou d’une recette, si vous l’acceptez. La recherche sur le web d’un complément inconnu s’exécute chez Anthropic, aux États-Unis, à partir du seul nom, de la marque ou du code-barres du produit. Tout le reste s’exécute")
        s=once(s,"L’un et l’autre traitent vos données strictement","Tous traitent ce qu’ils reçoivent strictement")
        s=once(s,"transmises à OpenAI pour identifier les aliments, vos données de santé",f"transmises à OpenAI pour identifier les aliments, et des photos de cuisine et de recettes que vous avez accepté d’envoyer (Déclaration de confidentialité, section {N}), vos données de santé")
    return s
import subprocess
os.makedirs(R+'/food-2026-12',exist_ok=True)
for loc in ('en','fr'):
    for k,f in (('privacy_policy',privacy),('ai_analysis',ai)):
        open(f'{R}/food-2026-12/{k}.{loc}.md','w').write(f(open(f'{S}/legal/live/{k}.{loc}.md').read(),loc,True))
        orig=subprocess.run(['git','-C',S+'/wt/integ','show',f'HEAD:docs/legal/texts/{k}.{loc}.md'],capture_output=True,text=True,check=True).stdout
        out=f(orig,loc,False); assert '—' not in out; open(f'{R}/texts/{k}.{loc}.md','w').write(out)
print('ok')
