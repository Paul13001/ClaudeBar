# ClaudeBar ✳︎

Une petite app pour la **Touch Bar** des MacBook Pro qui affiche ce que fait **Claude Code** en direct et permet de lui répondre sans toucher au clavier.

![Démo de ClaudeBar](demo.gif)

<sub>Animation générée avec les vraies vues de l'app sur un scénario d'exemple (`ClaudeBar --demo demo.gif`).</sub>

## Ce qu'elle fait

- **Barre d'accueil** : statut, jauge de contexte, session de 5 h, **activité du jour** (réponses et tokens) et **modèle** utilisé. Le bouton **Commande** à droite ouvre la liste des commandes.

- **Statut en direct** : Claude travaille (depuis combien de temps, quel outil), a fini, ou attend ton autorisation.
- **Jauge de contexte** : verte, orange, puis rouge. À 80 %, une notification apparaît et un bouton `🧹 /compact` remplace « Réessaie ».
- **Session de 5 h** : un anneau et le temps avant la remise à zéro.
- **Commandes en un tap** : « oui, continue », « Réessaie », « Résumé », « Stop »… Tu les modifies dans `~/.claudebar/commands.json`.
- **Envoyer la sélection** : surligne une erreur n'importe où, puis « Explique » ou « Corrige ».
- **Boutons d'autorisation** : Oui, Toujours ou Non, directement sur la Touch Bar.
- **Alerte « Claude a fini »**, avec ou sans son.
- **Raccourci ⌃⌥C** (Control + Option + C) : ouvre ClaudeBar sur la Touch Bar de n'importe où.
- **Avec [MacBar](https://github.com/Paul13001/MacBar)** : macOS n'accepte le bouton que d'une seule app dans la bande de droite, alors MacBar y affiche deux boutons côte à côte : ✳︎ pour ClaudeBar (jaune = autorisation, vert = fini) et la température pour MacBar.
- **Menu ✳︎** dans la barre des menus : coûts estimés (aujourd'hui, 7 jours, 30 jours), ouverture d'un projet récent dans Claude Code, lancement au démarrage.

## Installation

Il faut un Mac avec Touch Bar, macOS 13 ou plus récent, et les outils en ligne de commande Xcode (`xcode-select --install`).

```bash
git clone https://github.com/Paul13001/ClaudeBar.git
cd ClaudeBar
./build.sh
cp -R ClaudeBar.app /Applications/
open /Applications/ClaudeBar.app
```

Ensuite, autorise ClaudeBar dans **Réglages Système → Confidentialité et sécurité → Accessibilité**. C'est nécessaire pour envoyer les commandes.

Pour les boutons d'autorisation, ajoute ce hook dans `~/.claude/settings.json` (l'app crée le script toute seule au lancement) :

```json
"hooks": {
  "Notification": [
    { "matcher": "permission_prompt",
      "hooks": [ { "type": "command", "command": "sh \"$HOME/.claudebar/permission-hook.sh\" 2>/dev/null || true", "timeout": 5 } ] }
  ]
}
```

## Comment ça marche

- L'app lit les journaux de Claude Code dans `~/.claude/projects/` (rien n'est envoyé sur Internet).
- Elle place la Touch Bar avec les API privées de macOS (`DFRFoundation`), comme le font MTMR ou Pock.
- Elle tient dans un seul fichier, `main.swift`, compilé avec `swiftc` sans projet Xcode.

Les coûts sont des **estimations** au tarif de l'API. Avec un abonnement Pro ou Max, tu ne paies pas ces montants.

Le logo Claude vient de [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Claude_AI_symbol.svg). Projet non officiel, sans lien avec Anthropic.
