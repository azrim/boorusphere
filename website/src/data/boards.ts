export type EngineFamily =
  | 'Danbooru'
  | 'Gelbooru'
  | 'Moebooru'
  | 'e621'
  | 'Philomena'
  | 'Shimmie';

export interface PresetBoard {
  id: string;
  homepage: string;
  host: string;
  engine: EngineFamily;
  parserLabel: string;
  hasApiKeyLink: boolean;
  apiKeyUrl?: string;
  searchUrl: string;
  tagSuggestionUrl: string;
  postUrl: string;
}

export interface SupportedEngine {
  name: string;
  noteKey:
    | 'danbooru'
    | 'gelbooru2'
    | 'gelbooru1'
    | 'moebooru'
    | 'e621'
    | 'shimmie'
    | 'szurubooru'
    | 'philomena';
  filterFamily?: EngineFamily;
}

export const PRESET_BOARDS: PresetBoard[] = [
  {
    id: 'Safebooru',
    homepage: 'https://safebooru.org',
    host: 'safebooru.org',
    engine: 'Gelbooru',
    parserLabel: 'Gelbooru 0.2',
    hasApiKeyLink: false,
    searchUrl:
      'index.php?page=dapi&s=post&q=index&tags={tags}&pid={page-id}&limit={post-limit}',
    tagSuggestionUrl: 'autocomplete.php?q={tag-part}',
    postUrl: 'index.php?page=post&s=view&id={post-id}',
  },
  {
    id: 'Danbooru',
    homepage: 'https://danbooru.donmai.us',
    host: 'danbooru.donmai.us',
    engine: 'Danbooru',
    parserLabel: 'Danbooru JSON',
    hasApiKeyLink: true,
    apiKeyUrl: 'https://danbooru.donmai.us/profile',
    searchUrl: 'posts.json?tags={tags}&page={page-num}&limit={post-limit}',
    tagSuggestionUrl:
      'autocomplete.json?search[query]={tag-part}&search[type]=tag_query&limit={post-limit}',
    postUrl: 'posts/{post-id}',
  },
  {
    id: 'Gelbooru',
    homepage: 'https://gelbooru.com',
    host: 'gelbooru.com',
    engine: 'Gelbooru',
    parserLabel: 'Gelbooru 0.2 JSON',
    hasApiKeyLink: true,
    apiKeyUrl: 'https://gelbooru.com/index.php?page=account&s=options',
    searchUrl:
      'index.php?page=dapi&s=post&q=index&tags={tags}&pid={page-id}&limit={post-limit}&json=1',
    tagSuggestionUrl:
      'index.php?page=autocomplete2&term={tag-part}&type=tag_query&limit={post-limit}',
    postUrl: 'index.php?page=post&s=view&id={post-id}',
  },
  {
    id: 'Konachan',
    homepage: 'https://konachan.net',
    host: 'konachan.net',
    engine: 'Moebooru',
    parserLabel: 'Moebooru JSON',
    hasApiKeyLink: false,
    searchUrl: 'post.json?tags={tags}&page={page-num}&limit={post-limit}',
    tagSuggestionUrl:
      'tag.json?name=*{tag-part}*&order=count&limit={post-limit}',
    postUrl: 'post/show/{post-id}',
  },
  {
    id: 'Yandere',
    homepage: 'https://yande.re',
    host: 'yande.re',
    engine: 'Moebooru',
    parserLabel: 'Moebooru JSON',
    hasApiKeyLink: false,
    searchUrl: 'post.json?tags={tags}&page={page-num}&limit={post-limit}',
    tagSuggestionUrl:
      'tag.json?name=*{tag-part}*&order=count&limit={post-limit}',
    postUrl: 'post/show/{post-id}',
  },
  {
    id: 'Rule34',
    homepage: 'https://rule34.xxx',
    host: 'rule34.xxx',
    engine: 'Gelbooru',
    parserLabel: 'Gelbooru 0.2',
    hasApiKeyLink: true,
    apiKeyUrl: 'https://rule34.xxx/index.php?page=account&s=options',
    searchUrl:
      'index.php?page=dapi&s=post&q=index&tags={tags}&pid={page-id}&limit={post-limit}',
    tagSuggestionUrl: 'autocomplete.php?q={tag-part}',
    postUrl: 'index.php?page=post&s=view&id={post-id}',
  },
  {
    id: 'E621',
    homepage: 'https://e621.net',
    host: 'e621.net',
    engine: 'e621',
    parserLabel: 'e621 JSON',
    hasApiKeyLink: false,
    searchUrl: 'posts.json?tags={tags}&page={page-num}&limit={post-limit}',
    tagSuggestionUrl:
      'tags/autocomplete.json?search[name_matches]={tag-part}',
    postUrl: 'posts/{post-id}',
  },
  {
    id: 'Derpibooru',
    homepage: 'https://derpibooru.org',
    host: 'derpibooru.org',
    engine: 'Philomena',
    parserLabel: 'Philomena JSON',
    hasApiKeyLink: false,
    searchUrl:
      'api/v1/json/search/images?q={tags}&per_page={post-limit}&page={page-num}',
    tagSuggestionUrl: 'api/v1/json/search/tags?q=*{tag-part}*',
    postUrl: 'images/{post-id}',
  },
  {
    id: 'Ponybooru',
    homepage: 'https://ponybooru.org',
    host: 'ponybooru.org',
    engine: 'Philomena',
    parserLabel: 'Philomena JSON',
    hasApiKeyLink: false,
    searchUrl:
      'api/v1/json/search/images?q={tags}&per_page={post-limit}&page={page-num}',
    tagSuggestionUrl: 'api/v1/json/search/tags?q=*{tag-part}*',
    postUrl: '{post-id}',
  },
  {
    id: 'Rule34 Paheal',
    homepage: 'https://rule34.paheal.net',
    host: 'rule34.paheal.net',
    engine: 'Shimmie',
    parserLabel: 'Shimmie XML',
    hasApiKeyLink: false,
    searchUrl:
      'api/danbooru/find_posts?tags={tags}&limit={post-limit}&page={page-num}',
    tagSuggestionUrl: 'api/internal/autocomplete?s={tag-part}',
    postUrl: 'post/view/{post-id}',
  },
];

export const SUPPORTED_ENGINES: SupportedEngine[] = [
  { name: 'Danbooru', noteKey: 'danbooru', filterFamily: 'Danbooru' },
  { name: 'Gelbooru 0.2', noteKey: 'gelbooru2', filterFamily: 'Gelbooru' },
  { name: 'Gelbooru 0.1.x', noteKey: 'gelbooru1' },
  { name: 'Moebooru', noteKey: 'moebooru', filterFamily: 'Moebooru' },
  { name: 'e621', noteKey: 'e621', filterFamily: 'e621' },
  { name: 'Shimmie', noteKey: 'shimmie', filterFamily: 'Shimmie' },
  { name: 'Szurubooru', noteKey: 'szurubooru' },
  { name: 'Philomena', noteKey: 'philomena', filterFamily: 'Philomena' },
];
