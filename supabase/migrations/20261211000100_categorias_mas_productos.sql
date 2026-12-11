-- Radar de Precios AR — Más productos en Categorías (11/12/2026)
--
-- Antes: 42.083 de 81.234 productos tenían categoría (52 %). Muchos de los que faltaban usan
-- abreviaturas de las cadenas ("Cel Samsung", "Lav Cfi 8kg", "Hg Rem Mc") o son rubros que no
-- tenían categoría (juguetes y libros). Se agregan dos categorías, reglas nuevas y se clasifican
-- de nuevo solo los productos SIN categoría (los que ya tenían no se tocan).
-- Las reglas también se usan en cada carga diaria (aplicar_snapshot clasifica los productos nuevos).
-- Tienen prioridad 90 o más: solo deciden cuando ninguna regla anterior coincide, así no cambian
-- cómo se clasifican los productos que ya entraban en otra categoría.

insert into public.categorias (id, slug, nombre, icono, grupo, orden, rubro) values
  (24, 'juguetes', 'Juguetes',          'toys',      'otros', 79, 'hogar'),
  (25, 'libreria', 'Librería y libros', 'menu_book', 'otros', 80, 'otros')
on conflict (id) do nothing;

insert into public.categoria_reglas (categoria_id, patron, prioridad) values
  -- Tecnología: "auriculares?" no tomaba "auricular" (163 productos), más cargadores y cables
  (19, '\m(auricular\w*|parlante\w*|joystick\w*|power ?bank\w*|smartwatch\w*|reloj inteligente|cargador\w* (usb|tipo c|para celular|rapido)|cable (usb|hdmi|tipo c|lightning)\w*)\M', 92),
  -- Celulares: las cadenas abrevian "Cel Samsung a15 128gb"
  (17, '^cel\M', 92),
  -- Televisores: "Led 43 Smart Philco", "Led Tv 50"
  (16, '^led (tv|\d{2})\M|^led .*\m(uhd|4k|fhd|qled|nanocell\w*|android tv|google tv|googl)\M', 92),
  -- Electrodomésticos con abreviaturas ("Aa" aire acondicionado, "Lav" lavarropas, "Vent" ventilador)
  (15, '^(?!.*\m(molde\w*|mold|papel|bolsa\w*|repuesto\w*|funda\w*)\M)(^aa (port\w*|fc|f ?c|inv\w*|split|frio|vent|midea|bgh|philco|surrey|hisense|lg|samsung|tcl|carrier|noblex|rca|kelvinator|hitachi|sansei|electrolux|top house|alaska)\M|^aire (acon\w*|split|frio|f ?c|inv\w*|portatil|bgh|philco|alaska|lg|samsung|tcl|carrier|noblex|rca|hisense|surrey|midea|top house|kelvinator|hitachi|sansei)\M|^lav (cfi|cf|carga|aut\w*|drean|philco|bgh|tcl|midea|samsung|lg|whirlpool|gafa|electrolux|koh|candy|patrick|ariston|longvie|eslabon|smartlife|\d+ ?kg?)\M|^vent (de pie|de techo|de pared|techo|pared|turbo|tec|ret|re|t|industrial|\d+)\M|\m(aire acond\w*|aire split|split (inverter|frio)|lavarropas?|secarropas?|ventilador\w*|caloventor\w*|estufa\w*|air ?fryer\w*|freidora\w*|horno electrico|anafe\w*|freezer\w*|heladera\w*|microondas|pava electrica|cafetera\w*|tostadora\w*|sandwichera\w*|licuadora\w*|batidora\w*|procesadora\w*|minipimer\w*|planchita\w*|secador de (pelo|cabello)|cepillo de aire|rizador\w*|aspiradora\w*|termotanque\w*|calefactor\w*|purificador\w*)\M|^cocina \S*\s*\d+ ?cm\M|^cocina (multigas|a gas|indust\w*|volcan|orbis|longvie|escorial|drean|patrick|florencia|morelli|domec|eslabon)\M)', 93),
  -- Juguetes (categoría nueva)
  (24, '^(?!.*\m(fideos?|pastas?|rebozad\w*|nuggets?|bocaditos?|patitas|galletitas?|chocolate\w*|golosin\w*)\M).*\m(juguetes?|juguet\w*|muneca\w*|munequ\w*|peluche\w*|playset\w*|puzzle\w*|rompecabezas|lego|hot wheels|barbie|playmobil|nerf|x shot|autitos?|radio control|didactic\w*|juego (de mesa|sensorial|didactico|de encastre)|juegos de mesa|masa para modelar|plastilina\w*|burbujero\w*|pistola de agua|trompo\w*|slime|figura de accion|monopatin\w*|triciclo\w*|bebote\w*|majorette|matchbox|burago|cocinita\w*|sonajero\w*|mordillo\w*|baby shark|paw patrol|bluey|frozen)\M', 91),
  -- Librería y libros (categoría nueva; "Lb" son libros)
  (25, '^lb\M|^sobres?\M|^(?!.*\m(labial\w*|ojos|cejas|delineador\w*|labios|maquillaje|corrector\w*|ojo|glace|reposteria)\M).*\m(libros?|cuadernos?|cuadernillo\w*|lapices|lapiz|lapicera\w*|boligrafo\w*|birome\w*|marcador(es)?|resaltador\w*|crayon\w*|crayones|cartuchera\w*|carpeta\w*|repuesto (de )?hojas|hojas (rayadas|cuadriculadas|lisas|a4|oficio)|resma\w*|papel (calcar|crepe|seda|glase|afiche)|cartulina\w*|goma de borrar|sacapuntas|plasticola|voligoma|agenda\w*|block de hojas|anotador\w*|cinta adhesiva|abrochadora\w*|etiquetas escolares|mapas? (escolar|n\w*))\M', 90),
  -- Perfumería: tinturas, maquillaje y abreviaturas ("Sha" shampoo, "Myb" Maybelline)
  (11, '^(sha|issue|myb)\M|^color (perm|nutrisse|koleston|igora|excellence|casting|imedia|colorsilk|tono|crema)\M|\m(coloracion\w*|tintura\w*|tinte (capilar|para cabello)|keratina\w*|maybelline|base de maquillaje|mascara de pestanas|delineador\w*|labial\w*|rimel|esmalte\w* (de|para) unas|quitaesmalte\w*|preserv\.?|preservativos?|alcohol en gel|alcohol (etilico|fino|medicinal)|corrector (de ojeras|liquido fitme|fitme))\M', 94),
  -- Almacén: abreviaturas ("Fid" fideos, "Merm" mermelada), dulces, frutos secos y semillas
  (1, '^(fid|merm)\M|\m(dulce de (membrillo|batata|higo|zapallo|frutilla|durazno)|mermelada\w*|gelatina\w*|endulzante\w*|granola\w*|frutos secos|mix de frutos|nueces|almendras|pasas de uva|castanas de caju|mani (salado|tostado|con cascara)|maiz (pisado|para pochoclo|blanco|amarillo|partido)|pochoclo\w*|fideos?|semillas de (chia|lino|girasol|sesamo)|chia|quinoa|harina de \w+|pan rallado)\M', 96),
  -- Ropa: prefijos de las cadenas ("Hg", "Om", "Tw", "Rem" remera, "Hav" Havaianas)
  (23, '^(?!.*\m(depilat\w*|cera|crema|gel|pomada|betun|esponja\w*|limpia\w*|cepillo\w*|plantilla\w*)\M).*(^(hg|musc)\M|^are (vedetin\w*|ved|bom\w*|top|trusa|body|culotte|colaless|corp\w*|boxer)\M|^(om|tw) (rem|paw|pant|buzo|short|body|bermuda|campera|musc|pijama)\M|^sp (camp|pant|rem|buzo|calza|short|top|musc)\M|^hav (ojo|sand)|\m(rem (mc|ml|nina|nino|bbe|est)|bom (vedetin\w*|tiro|morley|alg|nina|clasica)|vedetina\w*|panty\w*|boxer\w*|pijama\w*|camison\w*|calza (larga|corta|deport\w*)|joggin\w*|campera\w*|buzo (canguro|con capucha|polar|nino|nina)|musculosa\w*|corpino\w*|bikini\w*|ojotas?|havaianas|sandalias?|zuecos?|pantuflas?|soquetes?|zoquetes?|medias? (deport\w*|clasica|soquete|crew|invisible|nino|nina|dama|hombre)|bata (polar|toalla|dama)|body (m ?c|m ?l|bebe|nina|nino)|top (deporte|microfibra|morley|largo)|denim)\M)', 95),
  -- Hogar y bazar: el tipo de producto suele ir primero ("Bowl", "Molde", "Globo"), así no se confunde "x Bandeja"
  (14, '^(herm|org|pl|acol|ad)\M|^x\d+ (esfera\w*|clip\w*|bola\w*)|\m(set|juego) de (cubiertos|cuchillos|ollas|sartenes|vasos|copas|tazas|platos|toallas|sabanas|living|jardin|bano|cocina \d+p|te|cafe|mate)\M|^(bowls?|jarros?|jarras?|mugs?|tazas?|bandejas?|cacerolas?|cocotte|cocot|fuentes?|fuenton\w*|moldes?|frascos?|contenedor\w*|cestos?|canastos?|canastas?|cestas?|macetas?|maceteros?|floreros?|velas?|velon\w*|globos?|botellas?|termos?|espatulas?|cucharon\w*|coladores?|ralladores?|budineras?|tarteras?|asaderas?|parrillas?|perchas?|valijas?|mochilas?|bolsos?|conservadoras?|jaboneras?|portarrollos?|alfombras?|cortinas?|manteles?|mantel|individuales?|repasador\w*|servilletas? de tela|sabanas?|toallon\w*|toallas? (de )?(mano|cara|bano|playa|cocina|\d+ ?x ?\d+))\M|\m(hermetico\w*|organizador\w*|almohadon\w*|acolchado\w*|frazada\w*|cubrecama\w*|cubre ?colchon\w*|sahumerio\w*|difusor\w*|aromatizador\w*|adorno\w*|arbolito\w*|arbol (de navidad|navideno|\d+)|guirnalda\w*|pesebre\w*|esferas? (navid\w*|brill\w*|perlad\w*|\d+ ?cm|de vidrio|x ?\d+)|basurero\w*|escobillon\w*|escobilla\w*|mopa\w*|cabo (de escoba|madera|metal)|abrelatas|sacacorchos|carbon vegetal|encendedor\w*|portavela\w*|porta vela\w*|luces (de navidad|navidenas|led)|juego de luces|manta polar|mantas?)\M', 98),
  -- Herramientas y ferretería
  (21, '\m(lija\w*|pincel\w* (hogar|pintor\w*|n ?\d+)|rodillo (para pint\w*|pintor\w*|rapifix|antigota)|mini rodillo|cinta (de embalar|aisladora|metrica|doble faz|de papel)|tarugo\w*|tornillo\w*|clavo\w*|piton\w*|candado\w*|sellador\w*|pegamento\w*|la gotita|poxipol|poxiran|compresor(es)?|manguera\w*|regadera\w*|tijera de podar|serrucho\w*|escalera\w*|kit instalacion|kit \d+ lijas|precinto\w*)\M', 97);

-- Productos sin categoría: la regla que coincide con menor prioridad.
update public.productos p
   set categoria_id = r.categoria_id
  from (
    select distinct on (p2.id) p2.id, cr.categoria_id
      from public.productos p2
      join public.categoria_reglas cr on p2.busqueda ~ cr.patron
     where p2.categoria_id is null
     order by p2.id, cr.prioridad, cr.id
  ) r
 where p.id = r.id and p.categoria_id is null;

-- Los que siguen sin categoría toman la de la misma oferta online (mismo código de barras).
update public.productos p
   set categoria_id = o.categoria_id
  from (
    select distinct on (ean) ean, categoria_id
      from public.ofertas_online
     where ean is not null and categoria_id is not null
     order by ean, actualizado desc
  ) o
 where p.categoria_id is null and p.ean = o.ean;
