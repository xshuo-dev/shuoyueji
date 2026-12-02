import 'dart:ui' show Color;

/// Scene accent palette for the immersive backgrounds.
///
/// Every gradient stop, glow and vignette colour used by the scene
/// painters lives here instead of as a bare hex literal at the call site.
/// Names follow a colour family plus a luminance ladder (01 = darkest),
/// so a scene can reach for "one step warmer" without inventing a new
/// value. Values are unchanged from the original hand-tuned art.
abstract final class SceneAccents {
  // 
  static const amber01 = Color(0xFFBFB49B);
  static const amber02 = Color(0xFFE1B68B);
  static const amber03 = Color(0x66D8BEA4);
  static const amber04 = Color(0xFFE7BE86);
  static const amber05 = Color(0xA8DEBF9E);
  static const amber06 = Color(0xA8DFC2A2);
  static const amber07 = Color(0x80E8C4A0);
  static const amber08 = Color(0x5CEAC6A2);
  static const amber09 = Color(0xA8E6C9AB);
  static const amber10 = Color(0x14E9C9A8);
  static const amber11 = Color(0x90E6D0B9);
  static const amber12 = Color(0x3DF0D2AE);
  static const amber13 = Color(0xFFE4D6BC);
  static const amber14 = Color(0x58E8D6C2);
  static const amber15 = Color(0x90EAD7C2);
  static const amber16 = Color(0xFFF2D7BC);
  static const amber17 = Color(0x3DF2D8B8);
  static const amber18 = Color(0x80F2D8B8);
  static const amber19 = Color(0x58EAD9C6);
  static const amber20 = Color(0x90EDD9C4);
  static const amber21 = Color(0x33F3D9BF);
  static const amber22 = Color(0x47F3D9BF);
  static const amber23 = Color(0x2EF3D9BF);
  static const amber24 = Color(0xFFE7DDBF);
  static const amber25 = Color(0xFFE7DFC9);
  static const amber26 = Color(0xFFF4DCC2);
  static const amber27 = Color(0x58EEDDCB);
  static const amber28 = Color(0xFFFFE5AE);
  static const amber29 = Color(0xFFFFE5C2);
  static const amber30 = Color(0xFFF6E6D6);
  static const amber31 = Color(0xFFFFE7B4);
  static const amber32 = Color(0xFFFFE8BC);
  static const amber33 = Color(0xFFF1EADB);
  static const amber34 = Color(0x1AFFE9D0);
  static const amber35 = Color(0x33FFE9D2);
  static const amber36 = Color(0x26FFE9D2);
  static const amber37 = Color(0xFFF7EFDC);
  static const amber38 = Color(0xFFF7F0DD);
  static const amber39 = Color(0xFFFFF0CE);
  static const amber40 = Color(0xFFFFF0CF);
  static const amber41 = Color(0xFFFFF0D8);
  static const amber42 = Color(0xFFFFF1CF);
  static const amber43 = Color(0xFFF8F1E5);
  static const amber44 = Color(0xFFFFF3D2);
  static const amber45 = Color(0xFFFFF3DF);
  static const amber46 = Color(0xFFFFF3E2);
  static const amber47 = Color(0x40FFF3E4);
  static const amber48 = Color(0xFFFFF5DB);
  static const amber49 = Color(0xFFFFF4E5);
  static const amber50 = Color(0xFFFFF4E9);
  static const amber51 = Color(0xFFFFF6DE);
  static const amber52 = Color(0xFFFBF6EC);
  static const amber53 = Color(0xFFFFF6E4);
  static const amber54 = Color(0xFFFFF6E7);
  static const amber55 = Color(0x40FFF6E8);
  static const amber56 = Color(0xFFFFF7EA);
  static const amber57 = Color(0x12FFF7EA);
  static const amber58 = Color(0xFFFFF8ED);
  static const amber59 = Color(0xFFFFFCF7);

  // 
  static const clay01 = Color(0xFF9B5B48);
  static const clay02 = Color(0xFFB0714F);
  static const clay03 = Color(0xFFB77E67);
  static const clay04 = Color(0x0DB77E67);
  static const clay05 = Color(0x8CB77E67);
  static const clay06 = Color(0x66B77E67);
  static const clay07 = Color(0xD2B77E67);
  static const clay08 = Color(0xFFC77E59);
  static const clay09 = Color(0xFFB9816C);
  static const clay10 = Color(0x47BC846C);
  static const clay11 = Color(0xD2BE866D);
  static const clay12 = Color(0x47C08A72);
  static const clay13 = Color(0x66C08A72);
  static const clay14 = Color(0x8CC08A72);
  static const clay15 = Color(0xD2C08A72);
  static const clay16 = Color(0xFFC88F77);
  static const clay17 = Color(0x8CC89478);
  static const clay18 = Color(0x47C89478);
  static const clay19 = Color(0x14C79A7A);
  static const clay20 = Color(0xAEC69A82);
  static const clay21 = Color(0xFFD99B62);
  static const clay22 = Color(0x73C7A088);
  static const clay23 = Color(0xAEC9A089);
  static const clay24 = Color(0xFFD5A080);
  static const clay25 = Color(0xAECFA78E);
  static const clay26 = Color(0xFFDDA77F);
  static const clay27 = Color(0xFFE9A66B);
  static const clay28 = Color(0x99D8AD88);
  static const clay29 = Color(0x66CEB096);
  static const clay30 = Color(0xFFE8B28C);
  static const clay31 = Color(0x66D3B79F);
  static const clay32 = Color(0x5CE6C09C);
  static const clay33 = Color(0xFFEBC4A4);
  static const clay34 = Color(0xFFE0C6B8);
  static const clay35 = Color(0xFFF1C6A4);
  static const clay36 = Color(0x14E8C9AE);
  static const clay37 = Color(0x80E8CBAE);
  static const clay38 = Color(0x3DECCBAA);
  static const clay39 = Color(0x5CEECBA8);
  static const clay40 = Color(0x80EFCBA8);
  static const clay41 = Color(0xFFF0DDD2);
  static const clay42 = Color(0xFFF3E1D3);
  static const clay43 = Color(0x33FFE1C4);
  static const clay44 = Color(0xFFF3E5D8);
  static const clay45 = Color(0xFFFFE7D6);
  static const clay46 = Color(0xFFFAF0E7);
  static const clay47 = Color(0xFFFFF3EE);
  static const clay48 = Color(0xFFFDF4EE);
  static const clay49 = Color(0xFFFFF7F2);

  // 
  static const lake01 = Color(0xFFDCE4E8);

  // 
  static const lilac01 = Color(0xFF211824);
  static const lilac02 = Color(0xFF504360);
  static const lilac03 = Color(0xFF8D789E);
  static const lilac04 = Color(0xFFB7AFC5);
  static const lilac05 = Color(0xFFE4E1E9);

  // 
  static const neutral01 = Color(0xFF1E1819);
  static const neutral02 = Color(0xFF2A2126);
  static const neutral03 = Color(0xFF2C222B);
  static const neutral04 = Color(0xFF4C3B4B);
  static const neutral05 = Color(0xFF485044);
  static const neutral06 = Color(0xFF65705D);
  static const neutral07 = Color(0xFF88798E);
  static const neutral08 = Color(0xFF947695);
  static const neutral09 = Color(0xFF78866A);
  static const neutral10 = Color(0xFF7D876D);
  static const neutral11 = Color(0xFF7F8F83);
  static const neutral12 = Color(0xFF9C8FA8);
  static const neutral13 = Color(0xFFB7B1C2);
  static const neutral14 = Color(0xFFC4B1B4);
  static const neutral15 = Color(0xFFDAD8E0);
  static const neutral16 = Color(0xFFE8E1E5);

  // 
  static const plum01 = Color(0xFF493149);
  static const plum02 = Color(0xFF4B384E);
  static const plum03 = Color(0xFFC188B1);
  static const plum04 = Color(0xFFC2AAC4);
  static const plum05 = Color(0xFFD2B6CE);
  static const plum06 = Color(0xFFD5B9D4);

  // 
  static const rose01 = Color(0x4D5F3B3C);
  static const rose02 = Color(0xFF5E3B42);
  static const rose03 = Color(0xFF5F3B45);
  static const rose04 = Color(0xFF6E3F4B);
  static const rose05 = Color(0xFF6E4340);
  static const rose06 = Color(0x996E4344);
  static const rose07 = Color(0x4A6E4344);
  static const rose08 = Color(0x2A6E4344);
  static const rose09 = Color(0x336E4344);
  static const rose10 = Color(0xFF6E4344);
  static const rose11 = Color(0x146E4A45);
  static const rose12 = Color(0xFF785046);
  static const rose13 = Color(0xFF76514A);
  static const rose14 = Color(0xFF8A4C48);
  static const rose15 = Color(0xFF87505F);
  static const rose16 = Color(0x8C7C5754);
  static const rose17 = Color(0xFF8A5561);
  static const rose18 = Color(0x948C5658);
  static const rose19 = Color(0x708C5658);
  static const rose20 = Color(0xE08C5658);
  static const rose21 = Color(0xFF9F5265);
  static const rose22 = Color(0xFF8B5965);
  static const rose23 = Color(0xFF9F5568);
  static const rose24 = Color(0xFFA45C70);
  static const rose25 = Color(0xFF9C6259);
  static const rose26 = Color(0x529C6259);
  static const rose27 = Color(0x709C6259);
  static const rose28 = Color(0xE09C6259);
  static const rose29 = Color(0xFFA56366);
  static const rose30 = Color(0xE0A56366);
  static const rose31 = Color(0x70A56366);
  static const rose32 = Color(0x94A56366);
  static const rose33 = Color(0x52A56366);
  static const rose34 = Color(0xFF9C6672);
  static const rose35 = Color(0xFF9C6976);
  static const rose36 = Color(0xFF9B697B);
  static const rose37 = Color(0xFFB96957);
  static const rose38 = Color(0x52B26F6F);
  static const rose39 = Color(0x94B26F6F);
  static const rose40 = Color(0xFFB36E80);
  static const rose41 = Color(0xBAAE7A6E);
  static const rose42 = Color(0xFFB27D8A);
  static const rose43 = Color(0xFFB5828F);
  static const rose44 = Color(0xFFC77E90);
  static const rose45 = Color(0xBAB8857C);
  static const rose46 = Color(0xFFD08E9D);
  static const rose47 = Color(0xFFD995A4);
  static const rose48 = Color(0xFFD99AAA);
  static const rose49 = Color(0xFFE0A2B0);
  static const rose50 = Color(0xFFE4B5B4);
  static const rose51 = Color(0xFFE2B4C4);
  static const rose52 = Color(0xFFE9BCC4);
  static const rose53 = Color(0xFFF0BFC1);
  static const rose54 = Color(0xFFEFC3C9);
  static const rose55 = Color(0xFFEAD0DA);
  static const rose56 = Color(0xFFF6E3E4);
  static const rose57 = Color(0xFFFBE4E6);
  static const rose58 = Color(0xFFF9E7E4);
  static const rose59 = Color(0xFFFCEBE7);
  static const rose60 = Color(0xFFFBEDEF);

  // 
  static const sand01 = Color(0xFF7A4A3C);
  static const sand02 = Color(0xFF805044);
  static const sand03 = Color(0xFF8A6252);
  static const sand04 = Color(0xBAB27E70);
  static const sand05 = Color(0x73BE947E);
  static const sand06 = Color(0x73C29A85);
  static const sand07 = Color(0x59C7A18F);
  static const sand08 = Color(0x66C7A18F);
  static const sand09 = Color(0x3DC9A98F);

  // 
  static const sky01 = Color(0xFF080D24);
  static const sky02 = Color(0xFF0B1029);
  static const sky03 = Color(0xFF0C122B);
  static const sky04 = Color(0xFF10131F);
  static const sky05 = Color(0xFF11132C);
  static const sky06 = Color(0xFF121420);
  static const sky07 = Color(0xFF0D1832);
  static const sky08 = Color(0xFF121826);
  static const sky09 = Color(0xFF151A28);
  static const sky10 = Color(0xFF111B2C);
  static const sky11 = Color(0xFF161A2E);
  static const sky12 = Color(0xFF161A35);
  static const sky13 = Color(0xFF171A35);
  static const sky14 = Color(0xFF141C42);
  static const sky15 = Color(0xFF1B1B40);
  static const sky16 = Color(0xFF211E42);
  static const sky17 = Color(0xFF1B2233);
  static const sky18 = Color(0xFF242342);
  static const sky19 = Color(0xFF22263B);
  static const sky20 = Color(0xFF20283A);
  static const sky21 = Color(0xFF24254C);
  static const sky22 = Color(0xFF232743);
  static const sky23 = Color(0xFF242843);
  static const sky24 = Color(0xFF1E2B4C);
  static const sky25 = Color(0xFF2B293C);
  static const sky26 = Color(0xFF2D2854);
  static const sky27 = Color(0xFF322D50);
  static const sky28 = Color(0xFF2A3247);
  static const sky29 = Color(0xFF34304D);
  static const sky30 = Color(0xFF2A3547);
  static const sky31 = Color(0xFF343063);
  static const sky32 = Color(0xFF2B364C);
  static const sky33 = Color(0xFF414467);
  static const sky34 = Color(0xFF3E4859);
  static const sky35 = Color(0xFF616D86);
  static const sky36 = Color(0xFF736FA7);
  static const sky37 = Color(0xFF69758D);
  static const sky38 = Color(0xFF74879B);
  static const sky39 = Color(0xFF8D8AC5);
  static const sky40 = Color(0xFF95A8BC);
  static const sky41 = Color(0xFF9FA6C8);
  static const sky42 = Color(0xFF9FA9CF);
  static const sky43 = Color(0xFFAEB6D6);
  static const sky44 = Color(0xFFB7B9DF);
  static const sky45 = Color(0xFFDDE6FF);
  static const sky46 = Color(0xFFEDEBFF);

  // 
  static const violet01 = Color(0xFF332547);
  static const violet02 = Color(0xFF39284F);
  static const violet03 = Color(0xFF4C3B68);
  static const violet04 = Color(0xFF594672);
  static const violet05 = Color(0xFF6A517D);
  static const violet06 = Color(0xFFAAA0D0);
  static const violet07 = Color(0xFFC4A5CC);
  static const violet08 = Color(0xFFB7AFCE);
  static const violet09 = Color(0xFFC8C2DF);
  static const violet10 = Color(0xFFC9C2DE);
  static const violet11 = Color(0xFFC9C4E0);
  static const violet12 = Color(0xFFD8D0EF);
  static const violet13 = Color(0xFFD9D2E8);
  static const violet14 = Color(0xFFDFD8EE);

  // 
  static const wine01 = Color(0x520B0808);
  static const wine02 = Color(0x330B0808);
  static const wine03 = Color(0x4D140E0E);
  static const wine04 = Color(0xFF2B2020);
  static const wine05 = Color(0xFF4A2E34);
  static const wine06 = Color(0xFF4A3032);
  static const wine07 = Color(0x1A4E3534);
  static const wine08 = Color(0xFF543B38);

}
