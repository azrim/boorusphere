export interface BlockerSamplePost {
  id: number;
  serverId: string;
  rating: 'S' | 'Q';
  format: 'JPEG' | 'PNG';
  dimensions: string;
  imageSrc: string;
  imageWidth: number;
  imageHeight: number;
  objectPosition: string;
  tags: string[];
  postUrl: string;
}

export const DEFAULT_BLOCKER_RULE = 'long_hair -twintails ~ undertale';

export const BLOCKER_HIDE_ALL_RULE =
  '1girl ~ undertale ~ blue_archive ~ no_humans';

export const BLOCKER_RULE_PRESETS = [
  DEFAULT_BLOCKER_RULE,
  'blonde_hair twintails',
  'no_humans ~ arknights',
] as const;

export const REAL_BLOCKER_POSTS: BlockerSamplePost[] = [
  {
    id: 7412956,
    serverId: 'Safebooru',
    rating: 'S',
    format: 'JPEG',
    dimensions: '1832x2048',
    imageSrc: '/images/blocker/post-7412956.jpg',
    imageWidth: 640,
    imageHeight: 715,
    objectPosition: '50% 34%',
    tags: ['1girl', 'arknights', 'grey_hair', 'head_wings', 'solo'],
    postUrl: 'https://safebooru.org/index.php?page=post&s=view&id=7412956',
  },
  {
    id: 7408613,
    serverId: 'Safebooru',
    rating: 'S',
    format: 'JPEG',
    dimensions: '1389x2048',
    imageSrc: '/images/blocker/post-7408613.jpg',
    imageWidth: 640,
    imageHeight: 944,
    objectPosition: '50% 26%',
    tags: [
      '1girl',
      'long_hair',
      'fox_ears',
      'hoshimi_miyabi',
      'zenless_zone_zero',
    ],
    postUrl: 'https://safebooru.org/index.php?page=post&s=view&id=7408613',
  },
  {
    id: 7406956,
    serverId: 'Safebooru',
    rating: 'S',
    format: 'JPEG',
    dimensions: '735x899',
    imageSrc: '/images/blocker/post-7406956.jpg',
    imageWidth: 640,
    imageHeight: 783,
    objectPosition: '50% 28%',
    tags: ['1girl', 'blonde_hair', 'long_hair', 'twintails', 'beret'],
    postUrl: 'https://safebooru.org/index.php?page=post&s=view&id=7406956',
  },
  {
    id: 7409006,
    serverId: 'Safebooru',
    rating: 'S',
    format: 'JPEG',
    dimensions: '1170x1458',
    imageSrc: '/images/blocker/post-7409006.jpg',
    imageWidth: 640,
    imageHeight: 798,
    objectPosition: '50% 24%',
    tags: ['lion', 'constellation', 'no_humans', 'original'],
    postUrl: 'https://safebooru.org/index.php?page=post&s=view&id=7409006',
  },
  {
    id: 7405861,
    serverId: 'Safebooru',
    rating: 'S',
    format: 'JPEG',
    dimensions: '942x1200',
    imageSrc: '/images/blocker/post-7405861.jpg',
    imageWidth: 640,
    imageHeight: 815,
    objectPosition: '50% 34%',
    tags: ['undertale', 'brown_hair', 'short_hair', 'glasses', 'crown'],
    postUrl: 'https://safebooru.org/index.php?page=post&s=view&id=7405861',
  },
  {
    id: 7397065,
    serverId: 'Safebooru',
    rating: 'S',
    format: 'JPEG',
    dimensions: '3000x4750',
    imageSrc: '/images/blocker/post-7397065.jpg',
    imageWidth: 640,
    imageHeight: 1013,
    objectPosition: '50% 24%',
    tags: ['blue_archive', 'blonde_hair', 'twintails', 'blue_eyes', 'halo'],
    postUrl: 'https://safebooru.org/index.php?page=post&s=view&id=7397065',
  },
];
