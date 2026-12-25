
-- NEXUS REACTOR MULTISHELL STARTUP

term.clear()
term.setCursorPos(1, 1)

print("================================")
print("       NEXUS REACTOR")
print("       MULTISHELL STARTUP")
print("================================")

if not multishell then
    print("[ERREUR] Multishell indisponible.")
    print("Un ordinateur compatible est necessaire.")
    return
end

print("[NEXUS] Verification des fichiers...")

if not fs.exists("/nexus_reactor.lua") then
    print("[ERREUR] nexus_reactor.lua introuvable.")
    return
end

print("[NEXUS] Recherche de l'API Mekanism...")

local reactor = nil

while not reactor do
    reactor = peripheral.find("fissionReactorLogicAdapter")

    if not reactor then
        print("[NEXUS] Reacteur non detecte. Nouvelle tentative...")
        sleep(2)
    end
end

print("[NEXUS] Reacteur detecte.")
print("[NEXUS] Creation de l'onglet controleur...")

local tab = multishell.launch({}, "/nexus_reactor.lua")

if not tab then
    print("[ERREUR] Impossible de lancer le controleur.")
    return
end

multishell.setTitle(tab, "NEXUS REACTOR")

print("[OK] Controleur lance dans un autre onglet.")
print("[OK] Cet onglet est reserve aux commandes.")
print("")
print("Commandes disponibles :")
print("nexus_reactor.lua status")
print("nexus_reactor.lua arm")
print("nexus_reactor.lua lock")
print("")
print("[NEXUS] Terminal pret.")
