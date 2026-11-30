use strict;
use warnings;
use utf8;
use Test::More;

require './share/functions.pl';

my $tweet = '<blockquote class="extra twitter-tweet" data-lang="ja">'
    . '<p lang="ja" dir="ltr">投稿 &amp; <a href="https://t.co/link">リンク</a></p>'
    . '&mdash; 著者 (@name) <a href="https://twitter.com/name/status/123">2017年4月1日</a>'
    . '</blockquote>';
my $script = '<script async src="//platform.twitter.com/widgets.js"></script>';
my $escaped = '<pre>&lt;script src="//platform.twitter.com/widgets.js"&gt;&lt;/script&gt;</pre>';
my $unrelated = '<blockquote><p>通常の引用</p></blockquote><script src="/a.js"></script>'
    . '<iframe src="https://www.slideshare.net/embed"></iframe>';
my $input = "前の本文\n$tweet\n$script\n$escaped\n$unrelated\n$tweet\n後の本文";
my $rendered = static_tweet_cards($input);
my @cards = $rendered =~ m{<figure class="tweet-card">.*?</figure>}sg;
is(scalar @cards, 2, 'renders both posts');
like($cards[0], qr{<strong>著者</strong></span><span class="tweet-card-handle">\@name</span>}, 'archived display name and handle form the header');
like($cards[0], qr{<p lang="ja" dir="ltr">投稿 &amp; <a href="https://t.co/link">リンク</a></p>},
    'preserves multibyte quote and inline links');
like($cards[0], qr{<figcaption[^>]+><div class="tweet-card-info"><a href="https://twitter.com/name/status/123" class="tweet-card-date">2017年4月1日</a>},
    'preserves the archived date and original status link');
unlike($rendered, qr{<script async src="//platform.twitter.com/widgets.js"}, 'drops the official loader');
ok(index($rendered, $escaped) >= 0 && index($rendered, $unrelated) >= 0,
    'leaves code examples, regular blockquotes and other embeds unchanged');
is(static_tweet_cards('<script src="https://platform.x.com/widgets.js?v=1"></script>'), '',
    'widget on the X hostname is also stripped');
is(static_tweet_cards('<script src="https://platform.twitter.com.example.org/widgets.js"></script>'),
    '<script src="https://platform.twitter.com.example.org/widgets.js"></script>',
    'unrelated script host is not recognized as the official widget');
like(render_article_html('<p>https://example.org</p>' . $tweet),
    qr{<a href="https://example.org">https://example.org</a>.*<figure class="tweet-card">}s,
    'article rendering still auto-links plain URLs');
like(static_tweet_cards('<blockquote class="twitter-tweet">投稿のみ</blockquote>'),
    qr{<blockquote>投稿のみ</blockquote>}, 'keeps archived text when no byline exists');

my $gallery = static_tweet_cards($tweet, {
    123 => {
        avatar => { src => '/static/tweets/avatar-name.webp' },
        media => [
            { src => '/static/tweets/123-1.webp', width => 480, height => 300, alt => '写真 "1"' },
            { src => '/static/tweets/123-2.webp', width => 300, height => 480, alt => '写真 2' },
            { src => 'https://example.org/3.webp', width => 300, height => 480 },
        ],
        link => { url => 'https://t.co/link', domain => 'gist.github.com', title => 'Sample & file' },
    },
});
like($gallery, qr{class="tweet-card-avatar" src="/static/tweets/avatar-name.webp"}, 'uses the archived local avatar');
like($gallery, qr{class="tweet-card-gallery is-scrollable" role="list" tabindex="0"}, 'multiple photos form a keyboard-accessible strip');
my @images = $gallery =~ m{<img src="(/static/tweets/123-\d.webp)"}g;
is_deeply(\@images, ['/static/tweets/123-1.webp', '/static/tweets/123-2.webp'], 'renders exactly the two local photos, in source order');
like($gallery, qr{alt="写真 &quot;1&quot;"}, 'escapes an image description');
unlike($gallery, qr{example\.org/3\.webp}, 'ignores non-local media paths');
like($gallery, qr{class="tweet-card-link-preview" href="https://t.co/link".*Sample &amp; file}s, 'renders an escaped link preview for a link in the tweet');
unlike(static_tweet_cards($tweet), qr{tweet-card-gallery}, 'unavailable media does not create an empty rail');

my $packed = '<blockquote class="twitter-tweet"><p><a href="https://t.co/link">https://t.co/link</a>'
    . '<a href="https://t.co/other">https://t.co/other</a><a href="https://t.co/last">最終リンク</a></p>'
    . '&mdash; 著者 (@name) <a href="https://twitter.com/name/status/123">2017年4月1日</a></blockquote>';
my $formatted = static_tweet_cards($packed, { 123 => { link => {
    url => 'https://t.co/link', domain => 'gist.github.com', title => 'Preview',
} } });
like($formatted, qr{</a> <a href="https://t.co/last">}, 'adjacent links do not run together');
my @link_urls = $formatted =~ m{href="https://t.co/link"}g;
is(scalar @link_urls, 1, 'replaces a raw URL with its preview without duplicating the link');

like($cards[0], qr{<a href="https://twitter.com/name/status/123" class="tweet-card-x-link"[^>]*><svg class="tweet-card-x-logo"}, 'X logo links to the original post');
my $activity = static_tweet_cards($tweet, { 123 => { engagement => { replies => 0, likes => 5050 } } });
like($activity, qr{<div class="tweet-card-actions"><span class="tweet-card-action-stat"><span class="tweet-card-stat-count">0</span> リプライ}, 'real zero is not confused with an unknown reply count');
like($activity, qr{<span class="tweet-card-stat-count">5\.0K</span> いいね}, 'compact like counts use the reference presentation');
like($cards[0], qr{<span class="visually-hidden">不明：</span>いいね}, 'unknown engagement is not invented');

like($cards[0], qr{<a class="tweet-card-privacy-link" href="https://help\.x\.com/en/x-for-websites-ads-info-and-privacy" target="_blank" rel="noopener noreferrer" aria-label="[^"]+"><svg class="tweet-card-info-icon"},
    'date row includes the reference privacy link and accessible info icon');

my $verified = static_tweet_cards($tweet, { 123 => { blue_verified => JSON::PP::true() } });
like($verified, qr{<strong>著者</strong><svg class="tweet-card-verified"[^>]+aria-label="Xの青バッジ"}, 'verified blue badge follows the display name');
for my $flag (undef, JSON::PP::false(), 'true') {
    unlike(static_tweet_cards($tweet, { 123 => { blue_verified => $flag } }), qr{tweet-card-verified},
        'unverified, unknown or nonboolean values do not render blue badges');
}

done_testing;
