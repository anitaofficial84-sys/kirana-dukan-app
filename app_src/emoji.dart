import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'catalog.dart';

class _Rule {
  final String emoji;
  final String keys;
  const _Rule(this.emoji, this.keys);
}

const _groupEmoji = <String, String>{
  'Flour & Grains': '🌾',
  'Pulses': '🍲',
  'Oil & Ghee': '🛢️',
  'Spices': '🧂',
  'Sugar, Salt & Tea': '🍵',
  'Dairy & Bread': '🥛',
  'Biscuits & Snacks': '🍪',
  'Sweets & Chocolate': '🍬',
  'Drinks': '🥤',
  'Cleaning': '🧼',
  'Personal Care': '🧴',
  'Puja & Home': '🪔',
  'Stationery': '✏️',
  'Plastic & Packing': '🛍️',
  'Vegetables & Fruit': '🥬',
  'Dry Fruit': '🌰',
};

// First matching rule wins. A key with a space matches anywhere in the name,
// a single word key must match a whole word.
const _rules = <_Rule>[
  _Rule('🍫', 'dairy milk|5 star|kitkat|munch|perk'),
  _Rule('🧂', 'masala|garam|kitchen king|namak|haldi|jeera|rai|hing|elaichi|laung|dalchini|ajwain|saunf|amchur'),
  _Rule('🌶️', 'mirch'),
  _Rule('🛢️', 'tel'),
  _Rule('🧈', 'ghee|vanaspati|makhan'),
  _Rule('🥛', 'dudh powder|dudh|doodh|milk|chaas|lassi|bournvita|horlicks|glass'),
  _Rule('🧅', 'pyaaz'),
  _Rule('🥔', 'aloo'),
  _Rule('🍅', 'tamatar'),
  _Rule('🧄', 'lahsun'),
  _Rule('🌿', 'adrak|dhaniya|patta|methi|mehndi|kasuri'),
  _Rule('🍋', 'nimbu'),
  _Rule('🥒', 'kheera'),
  _Rule('🥕', 'gajar'),
  _Rule('🥦', 'gobhi'),
  _Rule('🥬', 'palak|bhindi'),
  _Rule('🍆', 'baingan'),
  _Rule('🍌', 'kela'),
  _Rule('🍎', 'seb'),
  _Rule('🧼', 'sabun|lux|lifebuoy|dove|pears|cinthol|santoor|medimix|hamam|dettol|godrej|vim bar'),
  _Rule('🧺', 'surf|ariel|tide|wheel|rin|ghadi|nirma|washing'),
  _Rule('🧽', 'vim|pril|scrub'),
  _Rule('🪥', 'colgate|pepsodent|close|dabur|vicco|toothbrush'),
  _Rule('🪒', 'razor|shaving'),
  _Rule('🧹', 'jhadu|pocha'),
  _Rule('🗑️', 'dustbin'),
  _Rule('🌸', 'odonil|naphthalene'),
  _Rule('🦟', 'good knight|hit|all out|allout|mortein|spray'),
  _Rule('🧴', 'harpic|domex|lizol|colin|phenyl|shampoo|clinic|head|sunsilk|vaseline|fair|boroplus|powder|deodorant|fevicol|fevistick'),
  _Rule('💄', 'kajal|bindi|sindoor|kanghi|hair colour'),
  _Rule('🧀', 'paneer|cheese'),
  _Rule('🥚', 'ande|anda|egg|eggs'),
  _Rule('🍞', 'bread|pav|bun|rusk'),
  _Rule('🍦', 'cream'),
  _Rule('🥣', 'dahi|cornflakes|oats'),
  _Rule('🍿', 'popcorn'),
  _Rule('🍜', 'maggi|yippee|pasta|sewai'),
  _Rule('🍟', 'lays|kurkure|bingo|chips'),
  _Rule('🥨', 'namkeen|bhujia|mixture'),
  _Rule('🥠', 'papad'),
  _Rule('🍪', 'parle|good day|marie|hide|bourbon|monaco|krack|tiger|oreo|biscuit|50'),
  _Rule('🍬', 'toffee|eclairs|lollipop|mints|chewing gum|mango bite|pulse|chini|mishri'),
  _Rule('🍮', 'rasgulla|gulab jamun'),
  _Rule('🍯', 'gur|shahad|honey'),
  _Rule('🍵', 'chai|tea|label'),
  _Rule('☕', 'coffee|nescafe'),
  _Rule('🥤', 'pepsi|coca|cola|sprite|thums|fanta|limca|7up|mirinda|slice|cup|straw|soda'),
  _Rule('🧃', 'maaza|frooti|juice|glucon|tang|rooh afza|energy'),
  _Rule('💧', 'pani|water|bottle'),
  _Rule('🌾', 'aata|atta|maida|suji|besan|daliya|makka|jowar|bajra|ragi'),
  _Rule('🍚', 'chawal|basmati|poha|murmura'),
  _Rule('🌱', 'matar'),
  _Rule('🍲', 'daal|dal|rajma|chana|lobia|soya|badi|masoor|moong|urad'),
  _Rule('🌰', 'kaju|badam|kishmish|akhrot|pista|khajoor|munakka'),
  _Rule('🥜', 'makhana|mungfali'),
  _Rule('🥥', 'nariyal'),
  _Rule('🪔', 'agarbatti|dhoop|kapoor|diya'),
  _Rule('🕯️', 'mombatti|rui|batti'),
  _Rule('🔥', 'machis|lighter'),
  _Rule('🔋', 'battery'),
  _Rule('💡', 'bulb'),
  _Rule('🔦', 'torch'),
  _Rule('🏺', 'gangajal'),
  _Rule('🕉️', 'roli moli|mauli'),
  _Rule('📓', 'copy|register'),
  _Rule('🖊️', 'pen'),
  _Rule('✏️', 'pencil|eraser|sharpener'),
  _Rule('📏', 'scale'),
  _Rule('🎨', 'rang box'),
  _Rule('🛍️', 'poly|bag'),
  _Rule('🧻', 'tissue|foil|cling'),
  _Rule('🍽️', 'thali|plate'),
  _Rule('🧵', 'rassi'),
  _Rule('📼', 'tape'),
];

String _norm(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'\([^)]*\)'), ' ')
    .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

Map<String, String>? _byCatalog;
final Map<String, String> _cache = {};

String emojiFor(String name) {
  final hit = _cache[name];
  if (hit != null) return hit;
  final norm = _norm(name);
  final words = norm.split(' ').toSet();
  String? found;
  for (final r in _rules) {
    for (final k in r.keys.split('|')) {
      final ok = k.contains(' ') ? norm.contains(k) : words.contains(k);
      if (ok) {
        found = r.emoji;
        break;
      }
    }
    if (found != null) break;
  }
  if (found == null) {
    _byCatalog ??= () {
      final m = <String, String>{};
      for (final g in catalog) {
        final e = _groupEmoji[g.title] ?? '📦';
        for (final n in g.items) {
          m[_norm(n)] = e;
        }
      }
      return m;
    }();
    found = _byCatalog![norm] ?? '📦';
  }
  _cache[name] = found;
  return found;
}

// Small emoji in front of an item. It plays one short animation when the row
// shows up and again whenever it is tapped.
class AnimEmoji extends StatefulWidget {
  final String name;
  final double size;
  const AnimEmoji(this.name, {super.key, this.size = 28});

  @override
  State<AnimEmoji> createState() => _AnimEmojiState();
}

class _AnimEmojiState extends State<AnimEmoji> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void initState() {
    super.initState();
    c.forward();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  int get kind => widget.name.codeUnits.fold<int>(0, (a, b) => a + b) % 5;

  @override
  Widget build(BuildContext context) {
    final e = emojiFor(widget.name);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => c.forward(from: 0),
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: AnimatedBuilder(
            animation: c,
            child: Text(e, style: TextStyle(fontSize: widget.size)),
            builder: (_, child) {
              final t = c.value;
              final s = math.sin(t * math.pi);
              switch (kind) {
                case 0:
                  return Transform.translate(offset: Offset(0, -10 * s), child: child);
                case 1:
                  return Transform.rotate(angle: 0.35 * math.sin(t * math.pi * 3) * (1 - t), child: child);
                case 2:
                  return Transform.scale(scale: 1 + 0.3 * s, child: child);
                case 3:
                  return Transform.translate(offset: Offset(5 * s, -6 * s), child: child);
                default:
                  return Transform.translate(offset: Offset(6 * math.sin(t * math.pi * 4) * (1 - t), 0), child: child);
              }
            },
          ),
        ),
      ),
    );
  }
}
