import 'package:boorusphere/data/repository/booru/parser/autocomplete.dart';
import 'package:boorusphere/data/repository/booru/parser/booru_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/danbooru_json_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/e621_json_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/gelbooru_autocomplete_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/gelbooru_json_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/gelbooru_xml_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/moebooru_json_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/philomena_json_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/safebooru_xml_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/shimmie_xml_parser.dart';
import 'package:boorusphere/data/repository/booru/parser/szurubooru_json_parser.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'provider.g.dart';

@Riverpod(keepAlive: true)
List<BooruParser> booruParsers(Ref ref) {
  return <BooruParser>[
    PhilomenaJsonParser(),
    DanbooruJsonParser(),
    E621JsonParser(),
    GelbooruJsonParser(),
    GelbooruXmlParser(),
    MoebooruJsonParser(),
    SafebooruXmlParser(),
    ShimmieXmlParser(),
    SzurubooruJsonParser(),
    // The generic completion readers come last: their shape (a `label`/`value`
    // pair) is also carried by the engines' own autocomplete payloads, and a
    // sniffer that reads no category would strip it from an answer an engine
    // parser could have served.
    AutocompleteJsonParser(),
    GelbooruAutocompleteParser(),
  ];
}
