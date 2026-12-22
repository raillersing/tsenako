import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/tokens.dart';
import '../../import/presentation/import_preview_screen.dart';
import '../../receiving/presentation/receiving_screen.dart';

/// Guide d'utilisation : petits pas illustrés, un par workflow.
/// Contenu 100 % statique et hors-ligne.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: const Text("Guide d'utilisation")),
      body: ListView(
        padding: const EdgeInsets.all(TSpace.md),
        children: [
          _HeaderCard(isDark: isDark),
          const SizedBox(height: TSpace.md),
          const _ShortcutRow(),
          const SizedBox(height: TSpace.md),
          for (final section in _sections)
            _GuideSection(section: section, isDark: isDark),
          const SizedBox(height: TSpace.sm),
          Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: TSpace.lg),
              child: Text(
                'Tsenako fonctionne entièrement hors-ligne. '
                'Vos données restent sur le téléphone.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? TColors.nightInkSoft : TColors.inkSoft,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideSectionData {
  const _GuideSectionData({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.steps,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<String> steps;
}

const _sections = <_GuideSectionData>[
  _GuideSectionData(
    icon: Icons.storefront_outlined,
    title: '1. Créer vos produits',
    subtitle: 'La base de tout : votre catalogue',
    steps: [
      "Ouvrez l'onglet « Stock » en bas de l'écran.",
      'Choisissez une catégorie, puis appuyez sur « Nouveau produit ».',
      "Renseignez le nom, le prix de vente et l'unité (pc, kg, bte…). "
          "Pour les produits vendus au poids (kg, L), l'app gère les "
          'demi-mesures automatiquement.',
      "Ajoutez le prix d'achat si vous le connaissez : l'app calcule "
          'votre marge et vous alerte si elle passe sous votre cible.',
    ],
  ),
  _GuideSectionData(
    icon: Icons.upload_file,
    title: "2. Remplir l'inventaire avec un fichier Excel",
    subtitle: 'Le moyen le plus rapide pour démarrer',
    steps: [
      'Préparez un fichier .xlsx : colonne « Nom » et « Prix de vente » '
          'obligatoires ; catégorie, unité, quantité, date de péremption '
          'et code-barres en option.',
      "Ouvrez l'onglet « Inventaire » et appuyez sur la carte verte "
          '« Importer un inventaire (Excel) ».',
      "Choisissez votre fichier : l'app vérifie chaque ligne et vous "
          'montre un aperçu avec les erreurs à corriger.',
      'Appuyez sur « Importer » : produits, catégories et stock initial '
          "sont créés d'un coup.",
    ],
  ),
  _GuideSectionData(
    icon: Icons.point_of_sale,
    title: '3. Vendre en caisse',
    subtitle: 'Le quotidien, en trois gestes',
    steps: [
      "Ouvrez l'onglet « Vendre » et touchez un produit — ou scannez "
          'son code-barres avec le bouton scanner.',
      'Produit au kilo ou au litre : saisissez la quantité vendue '
          '(de 0,05 à 1 kg par exemple). Le prix se calcule tout seul.',
      'Appuyez sur « Payer », entrez le montant reçu : la monnaie à '
          "rendre s'affiche.",
    ],
  ),
  _GuideSectionData(
    icon: Icons.local_shipping_outlined,
    title: '4. Recevoir du stock',
    subtitle: 'Chaque arrivage est enregistré pour un stock juste',
    steps: [
      'Ouvrez « Plus → Réception de stock ».',
      'Scannez le code-barres du produit : il rejoint la réception. '
          'Si le code est inconnu, la fiche produit s\'ouvre avec le '
          'code déjà rempli — il ne reste que nom et prix à saisir.',
      "Indiquez la quantité reçue, le coût d'achat et, si besoin, la "
          'date de péremption.',
      'Validez : le stock et les lots (FEFO) sont mis à jour.',
    ],
  ),
  _GuideSectionData(
    icon: Icons.fact_check_outlined,
    title: "5. Faire un comptage d'inventaire",
    subtitle: 'Comparer le stock théorique et le réel',
    steps: [
      "Ouvrez l'onglet « Inventaire » puis « Nouveau comptage ».",
      'Saisissez les quantités réellement présentes en rayon.',
      "L'app calcule les écarts et met le stock à jour.",
    ],
  ),
  _GuideSectionData(
    icon: Icons.alarm_outlined,
    title: '6. Ne rien laisser périmer',
    subtitle: 'Les alertes DLC surveillent pour vous',
    steps: [
      'Sur la fiche produit, activez « Suivi de la date de péremption » '
          '(ou ajoutez la colonne DLC dans votre import Excel).',
      'À chaque réception, saisissez la date de péremption du lot.',
      "L'onglet « Alertes » liste ce qui expire bientôt ou est déjà "
          'périmé, pour agir avant la perte.',
    ],
  ),
  _GuideSectionData(
    icon: Icons.account_balance_outlined,
    title: '7. Suivre la caisse et la comptabilité',
    subtitle: 'Journal, sessions, dépenses, fournisseurs',
    steps: [
      'Chaque vente alimente le journal de caisse.',
      'Ouvrez une session en début de journée, fermez-la en fin : '
          "l'app vérifie le fond de caisse.",
      'Notez vos dépenses et vos fournisseurs pour un bénéfice réel, '
          'visible dans « Plus → Rapport de bénéfice ».',
    ],
  ),
  _GuideSectionData(
    icon: Icons.tips_and_updates_outlined,
    title: '8. Bon à savoir',
    subtitle: 'Astuces et sécurité de vos données',
    steps: [
      "Tout fonctionne sans internet : aucun réseau n'est utilisé.",
      'Pensez à faire une sauvegarde de temps en temps '
          '(« Plus → Sauvegarde ») : vous pourrez tout récupérer sur '
          'un autre téléphone.',
      'Le thème clair ou sombre se règle dans « Plus → Thème ».',
      'Les codes-barres doivent être des EAN/UPC valides pour être '
          'retrouvés au scan ; on les ajoute sur la fiche produit ou '
          'dans le fichier Excel.',
    ],
  ),
];

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final bg = isDark ? TColors.nightSand : TColors.okBg;
    final fg = isDark ? TColors.nightInk : TColors.ink;
    final accent = isDark ? TColors.lime : TColors.green900;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(TRadius.card),
        border: Border.all(color: accent.withValues(alpha: 0.35), width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.auto_stories_outlined,
              color: isDark ? TColors.green900 : Colors.white,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bienvenue dans Tsenako',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Huit petites leçons pour tenir votre marché sans '
                  'stress — et sans internet.',
                  style: TextStyle(fontSize: 13, color: fg, height: 1.35),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow();

  void _open(BuildContext context, String location, Widget fallback) {
    try {
      GoRouter.of(context).push(location);
    } catch (_) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => fallback));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: () => _open(
              context,
              '/import-inventory',
              const ImportInventoryScreen(),
            ),
            style: FilledButton.styleFrom(
              backgroundColor: isDark ? TColors.lime : TColors.green900,
              foregroundColor: isDark ? TColors.green900 : Colors.white,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TRadius.chip),
              ),
            ),
            icon: const Icon(Icons.upload_file, size: 18),
            label: const Text('Importer Excel'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () =>
                _open(context, '/receiving', const ReceivingScreen()),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(TRadius.chip),
              ),
              side: BorderSide(
                color: isDark ? TColors.lime : TColors.green900,
                width: 1.4,
              ),
            ),
            icon: const Icon(Icons.local_shipping_outlined, size: 18),
            label: const Text('Réception'),
          ),
        ),
      ],
    );
  }
}

class _GuideSection extends StatelessWidget {
  const _GuideSection({required this.section, required this.isDark});

  final _GuideSectionData section;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardBg = isDark ? TColors.nightCard : TColors.paper;
    final line = isDark ? TColors.nightLine : TColors.line;
    final ink = isDark ? TColors.nightInk : TColors.ink;
    final inkSoft = isDark ? TColors.nightInkSoft : TColors.inkSoft;
    final accent = isDark ? TColors.lime : TColors.green900;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: line),
      ),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isDark ? TColors.nightSand : TColors.okBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(section.icon, size: 20, color: accent),
          ),
          title: Text(
            section.title,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: ink,
            ),
          ),
          subtitle: Text(
            section.subtitle,
            style: TextStyle(fontSize: 12.5, color: inkSoft),
          ),
          iconColor: accent,
          collapsedIconColor: inkSoft,
          children: [
            for (var i = 0; i < section.steps.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      margin: const EdgeInsets.only(top: 1),
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: isDark ? TColors.green900 : Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        section.steps[i],
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
