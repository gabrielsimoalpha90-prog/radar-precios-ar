-- =====================================================================
-- Radar de Precios AR — Más reglas de categorías
-- Los comercios informan a SEPA nombres muy abreviados ("Sh", "Aco", "Galle",
-- "Yog", "Cerv"…). Estas reglas los reconocen. Menor prioridad = se evalúa antes.
-- =====================================================================

insert into public.categoria_reglas (categoria_id, patron, prioridad) values
  -- Cuidado personal que contiene palabras de otras categorías (crema, leche, agua…)
  (11, '\m(crem dent\w*|crema dental|crema de manos|crema corporal|crema facial|crema (para|de) peinar|cep dent\w*|pasta dental|leche (corporal|de limpieza|desmaquillante)|agua micelar)\M', 3),
  (12, '\m(panal\w*|babysec|pampers|huggies|toallitas humedas|mamadera\w*|oleo calcareo)\M', 6),
  (3,  '\m(cerv|cerveza\w*|vermouth|vermut|fernet|vino\w*|espum\w*|sidra|whisk\w*|vodka|licor\w*|aperitivo\w*|champan\w*)\M', 30),
  (7,  '\m(hamb|medall\w*|supercong\w*|bastoncitos|nuggets|rebozad\w*|papas? (congel\w*|noisette|bastón|baston))\M', 40),
  (5,  '\m(leberwurst|salchich\w*|fiamb\w*|jamon|salame\w*|mortad\w*|bondiola|matambre|chorizo\w*|milanesa\w*|pechuga\w*)\M', 41),
  (4,  '\m(yog|yogur\w*|yoghurt|lech|mantec\w*|ricotta|ricota|chocolatada|postrecito\w*|queso\w*|dulce de lech\w*|capelettini|ravioles|sorrentinos|noquis|tallarines frescos)\M', 42),
  (8,  '\m(galle\w*|gall|gallet\w*|bizcoch\w*|bizc|tostadas?|pepitos|oreo|tapas? p/\w*|cerealita|mana|surtido|crackers?|budin\w*|pan lactal|pan de molde|grisin\w*|vainillas|magdalena\w*|madalena\w*|rosquitas?|tortitas?)\M', 43),
  (1,  '\m(harin\w*|almidon|pimenton|aceto|aceit|acei|vainilla liquida|esencia de vainilla|polvo p/hornear|polvo para hornear|coco rallado|edulco\w*|edulcorant\w*|mermel\w*|sop|salero|polvo chocolatado|cacao|semola|leche de coco|sal (fina|gruesa|entrefina))\M', 44),
  (10, '\m(jab (polvo|liq ropa|liquido ropa|ropa|pan|blanco)|pastilla p/inodoro|limp\.?inod\w*|limp inod\w*|desinf\w*|desin|impia hornos|limpia hornos|removedor de sarro|prelavado|quitamanch\w*|lavand\w*|lavan|deterg\w*|p hig|rollo de cocina|suaviz\w*|repuesto quitamancha|esponj\w*|lustramueble\w*|insect\w*|bolsas? (de )?residuos)\M', 45),
  (2,  '\m(jug|jgo|jugo\w*|beb energ\w*|bebida\w*|monster|speed|gatorade|powerade|agua mineral|agua saborizada|soda|gaseosa\w*|isotonica|amargo serrano|tonica|pomelo|limonada)\M', 46),
  (11, '\m(sh|aco|deo|desod\w*|deso|bodyspray|body spray|roll-?on|maq\.? ?d?/?afeit\w*|maq afeit\w*|afeit\w*|toall fem\w*|toall feme|protec fem\w*|protec diar\w*|protectores|tampones|discos algod\w*|algodon|jab toc\w*|jab|jabon de tocador|enjuague\w*|apositos?|curitas|panuelos|talco|tintura|shampoo|acondicionador)\M', 48),
  (9,  '\m(alfa|alfajor\w*|bombon\w*|pastilla sabor\w*|pastillas|chicles?|chupetin\w*|maicitos|palitos|turron\w*|caramel\w*|gomit\w*|confites?|obleas?|chocolate\w*|choc)\M', 50);

-- Reclasifica una vez todo el catálogo con las reglas completas.
update public.productos p
   set categoria_id = r.categoria_id
  from (
    select distinct on (p2.id) p2.id, cr.categoria_id
      from public.productos p2
      join public.categoria_reglas cr on p2.busqueda ~ cr.patron
     order by p2.id, cr.prioridad, cr.id
  ) r
 where p.id = r.id and p.categoria_id is distinct from r.categoria_id;
