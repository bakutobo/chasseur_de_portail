extends RefCounted
## Cultures de noms imaginaires. Chaque culture : prénoms, radicaux et finales de patronymes.
## Les radicaux finissent par une consonne et les finales commencent par une voyelle (ou l'inverse) :
## toute combinaison reste prononçable.

const CULTURES := {
	"valdore": [
		"Aubin Célian Doriel Évrard Fabrel Gaubert Hélior Joris Lorian Maël Noam Orel Perrin Quentil Rémi Sacha Tanguy Ulysse Valère Yoric Anselme Brieuc Cassien Damien Élouan Florent Gildas Ilan Lubin Mathurin Nolan Octave Placide Ronan Sylvain Titouan Armel Corentin Loïs Marius",
		"Aubr Bellev Brum Cerv Chast Corm Delv Fauv Ferr Garl Grim Haut Lorv Marv Morl Ombr Pell Quill Roch Sav Tourn Valc Verd Vill Jov Calv",
		"ac aud ard elle ier in ois on ot eau ande ey"],
	"kelm": [
		"Adelmar Bastian Corvin Detlef Eberhart Falko Gerold Hauke Ingmar Jannis Kilian Lorenz Malte Norwin Ortwin Quirin Ruben Severin Tilman Ulrich Veit Wendel Arvid Benno Claas Diemo Emmerich Frido Gunnar Hanno Joris Kuno Leif Meinhard Niklot Raimund Sigurd Thore Volker Wolfram",
		"Ald Bruck Dorn Eich Falk Grau Hald Kess Lind Mor Nebel Osk Reif Stahl Tann Uhl Wend Zell Kron Sturz Harz Flad Gries Holm",
		"er mann hart feld bach ner inger wald rode stett au"],
	"solvar": [
		"Alvise Baldo Cesco Dario Elio Fosco Gavino Ilario Lauro Manfro Nevio Oreste Piero Ruggero Sandro Taddeo Ubaldo Vasco Amerigo Brando Corrado Donato Enzo Fabio Giacomo Loris Mirco Nando Orlando Pio Remo Saverio Tiziano Ugo Valerio Zeno Ennio Iacopo Rocco Teo",
		"Albor Bresc Calvar Dolc Fant Gherand Lomb Marz Monv Nerv Orsol Pand Rav Salm Tosc Vell Zanc Brugn Cors Ferl Grim Sarn",
		"ani ello etti ini one ucci aro ighi otti esi ato ano"],
	"nordh": [
		"Anskar Bjarke Dag Eskil Frode Gisle Halvar Ivar Jorund Kettil Ljot Mikkel Njord Orvar Rune Sindre Torben Ulvar Vidar Yngve Asmund Birk Eirik Folke Gaute Havard Ketil Loke Mads Odd Ragnvald Sten Trygve Vegard Arnor Brage Elof Kolbein Snorre Tormod",
		"Aker Birke Dal Eik Fjell Grann Hav Krog Lys Myr Nord Ras Sjo Skog Stor Tveit Ulv Vik Bratt Haug Sol Ravn",
		"sen rud berg strom gaard vold heim lund nes dahl by"],
	"ostrov": [
		"Anzel Bogdar Casimir Dragan Jaroš Kazimir Lubor Milan Nedko Ondrej Pavol Radim Slavek Tibor Vadim Vratko Zdenek Zoran Borut Dalibor Gojko Ignac Jurek Mirko Radovan Stanko Vuk Branek Cestmir Darko Evzen Ljubo Miodrag Nikodem Predrag Svatopluk Vitek Zbyszek Ratko Lesko",
		"Belv Borim Drahm Gorun Jelov Kalm Korv Lubar Mirot Nevr Ostrel Polv Radun Savor Tarn Vesk Vrab Zelm Drev Hrab Snez Turov",
		"ić ović enko ak ek ić uk anski evski arov ikov an"],
	"anglic": [
		"Alden Bram Callum Declan Ewan Fergus Garrick Hollis Idris Jory Keir Lennox Merrick Niall Osric Perrin Quill Rowan Stellan Tamsin Alfie Bowen Corwin Dashiell Emrys Finlay Gethin Harlan Ivor Kester Lachlan Morgan Orrin Piran Reece Silas Tobin Wystan Ansel Brodie",
		"Ash Black Brack Cald Elm Fen Hart Hollow Kestrel Lang Marsh Raven Red Stone Thorn Wether Whit Wyn Birch Frost Mill Cray",
		"wood well ford ridge combe ley worth gate brook shaw den"],
	"ibral": [
		"Abelardo Baltasar Ciro Duarte Elián Fausto Gaspar Iker Jacinto Leandro Mauricio Nuno Osvaldo Plácido Ramiro Salvio Tadeu Ulises Vitorio Yago Aurelio Bento Caetano Dorian Efraín Florián Horacio Ismael Lisandro Máximo Néstor Otávio Raimundo Severo Teodoro Valentín Amaro Cosme Ezequiel Jairo",
		"Alban Arrie Balma Calb Cast Esquiv Ferr Galv Mald Montaz Orteg Pared Quirt Rebol Sabin Tavar Urrut Vald Zamor Bráz Lobat Mourel",
		"eda ero ales ada uera osa ázar ido ares ueño eira anda"],
	"zahiri": [
		"Adnan Bassim Daoud Farès Ghali Hadi Idriss Jalil Karam Lotfi Mounir Nadir Qasim Rachid Samir Tarek Wassim Yazid Zahir Amir Anouar Fahd Hakim Ilyès Jawad Labib Majid Nabil Rayan Sofiane Taha Walid Younès Zaki Aymen Bilal Chadi Marwan Naïm Rida",
		"Bahr Dahm Fakhr Ghazl Hadd Jabr Khal Lahm Manz Nasl Qad Rahm Sabr Tahr Wahb Zahr Harb Sakr Najj Kasm",
		"aoui ani i ouni adi ami ari ouche oun"],
	"kwabe": [
		"Abayo Bakari Chidu Dayo Ekow Femi Gyasi Ikenna Jelani Kofi Lumo Mawuli Nnamdi Obi Paki Sefu Tendai Uche Wekesa Yaw Zuberi Adom Baraka Chike Dakarai Enam Fela Jabari Kwame Lanre Mosi Nuru Ode Simba Thabo Azubi Delali Kayode Sekou Tunde",
		"Aby Adem Bam Boad Dik Gbam Kant Kwarb Mbal Mens Ndaw Nkem Ofor Sankar Tshib Wal Yeb Zol Akw Ens",
		"eng ole anga eke ufo ade imbo ongo asi ara ula"],
	"tama": [
		"Afa Heimana Ioane Kahu Keoni Lio Manu Moana Nalu Ono Pita Rangi Sefo Tane Teiki Vaea Wiremu Ariki Hauoli Iosefa Koa Lupe Maui Niko Paora Raiatu Semisi Tamati Teva Viliami Ahi Fetu Hemi Kaimana Matai Penei Rehu Sione Toa Ulani",
		"Fa Ha Ka Ma Pa Ta Tu Va Lea Mau Nui Ra Sa Fonu",
		"leolo kaniho mahina toa paepae fanua lani vaka tini rangi moe"],
	"kaishi": [
		"Akio Botan Daichi Eiji Haruo Isamu Jiro Kaito Makoto Naoki Osamu Riku Sora Takumi Yuto Wei Jun Liang Ming Tao Xiang Yuan Zihao Bo Chen Hao Kenji Renji Shota Tsubasa Asahi Fumio Goro Hayate Itsuki Kazuki Minato Noboru Ren Susumu",
		"Aken Fuyo Hane Kaze Kuma Mato Mizo Niro Sawe Shiru Taku Umo Yame Hoso Kiro Tomu Aso Iro",
		"mori zaki gawa hara numa bayashi tsuka saka oka ide"],
	"helia": [
		"Alexios Brontis Damon Evander Filon Gregoris Iason Kosmas Leandros Menas Nikias Orestis Panos Sotiris Thanos Vasilis Zenon Achil Anatol Dion Elias Fotis Iro Kleon Lysandre Myron Nestor Pavlos Stratos Timon Aris Christos Doros Kyros Markos Petros Stelios Yannis Hektor Orion",
		"Andrak Chrysol Demet Galan Kalor Karav Lamar Mavron Nikel Pelag Sider Stavel Theop Xenar Zervan Kontar Vlach Pyrr",
		"akis opoulos idis ellis atos iou antis oudis as"],
	"yald": [
		"Alp Baris Cem Deniz Emre Ferit Gokan Hakan Ilker Kaan Levent Mert Nuri Orhan Polat Ruzgar Serkan Tolga Umut Volkan Yigit Atil Batu Cenk Doruk Efe Koray Melih Ozan Sinan Taylan Ufuk Yaman Aras Bora Kutay Onur Tuna Ege Erdem",
		"Akt Asl Bayr Dem Erv Gokm Karsh Kilm Ozb Sarm Tanr Tasl Turg Yalv Yilm Bozk Celm Ulk",
		"an han soy tekin demir oglu kaya alp er ay"],
}
