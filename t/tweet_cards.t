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
my $expected = '<figure class="tweet-card">' . "\n"
    . '<div class="tweet-card-label">X / Twitter</div>' . "\n"
    . '<blockquote><p lang="ja" dir="ltr">投稿 &amp; <a href="https://t.co/link">リンク</a></p></blockquote>' . "\n"
    . '<figcaption class="tweet-card-attribution">&mdash; 著者 (@name) <a href="https://twitter.com/name/status/123">2017年4月1日</a></figcaption>' . "\n"
    . '</figure>';
is(static_tweet_cards($input), "前の本文\n$expected\n\n$escaped\n$unrelated\n$expected\n後の本文",
    'multibyte content, attribution and links are preserved; only the widget script is dropped');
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

done_testing;
