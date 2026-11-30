use strict;
use warnings;
use utf8;
use Test::More;
use Digest::SHA qw(sha256_hex);
use Path::Tiny;
use HTML::Parser;

my $base = $ENV{PREVIEW_BASE_PATH} or die 'PREVIEW_BASE_PATH is required';
$base =~ s{/$}{};
$base = "/$base" unless $base =~ m{^/};

sub elements {
    my ($file) = @_;
    my @elements;
    HTML::Parser->new(
        api_version => 3,
        start_h => [sub {
            my ($tag, $attr) = @_;
            push @elements, { tag => $tag, %$attr };
        }, 'tagname, attr'],
    )->parse(path($file)->slurp_utf8)->eof;
    return \@elements;
}

my $css_version = substr(sha256_hex(path('blog/static/blog.css')->slurp_raw), 0, 12);
for my $page (qw(index.html archives.html entry/20170617.html entry/20170401.html)) {
    my $elements = elements("blog/$page");
    ok(
        scalar(grep { $_->{tag} eq 'link' && ($_->{href} // '') eq "$base/static/blog.css?v=$css_version" } @$elements),
        "$page loads the current content-versioned stylesheet",
    );
    my @scripts = map { $_->{src} }
        grep { $_->{tag} eq 'script' && defined $_->{src} } @$elements;
    is_deeply(
        \@scripts,
        [],
        "$page does not load any site JavaScript",
    );
}

my $home = elements('blog/index.html');
my ($home_pager) = path('blog/index.html')->slurp_utf8 =~ m{<ul class="pager">(.*?)</ul>}s;
like($home_pager, qr{<a href="\Q$base\E/entry/[^\"]+">Previous</a>}, 'home links to the previous entry');
like($home_pager, qr{<span aria-disabled="true">Next</span>}, 'home shows Next as disabled at the newest entry');
my ($disclosure) = grep { $_->{tag} eq 'details' && ($_->{class} // '') =~ /\bsidebar-about-mobile\b/ } @$home;
ok($disclosure, 'mobile sidebar uses a native disclosure');
ok(!exists $disclosure->{open}, 'mobile sidebar is initially closed');
ok(
    scalar(grep { $_->{tag} eq 'summary' && ($_->{class} // '') eq 'sidebar-about-toggle' } @$home),
    'the disclosure has a native toggle',
);
ok(
    scalar(grep { ($_->{class} // '') =~ /\bsidebar-about-desktop\b/ } @$home),
    'desktop has an always-visible version of the same overview',
);

for my $asset (qw(css/bootstrap.min.css js/bootstrap.bundle.min.js js/jquery.min.js)) {
    ok(!-e "blog/static/$asset", "$asset is not included in the generated site");
}

ok(!-e 'share/static/licenses/bootstrap.txt', 'obsolete standalone Bootstrap license asset is absent');
ok(!-e 'blog/static/licenses/bootstrap.txt', 'standalone Bootstrap license is not deployed');
like(path('blog/static/blog.css')->slurp_raw, qr/Copyright \(c\) 2011-2026 The Bootstrap Authors/,
    'the notice stays with the remaining inherited stylesheet rules');

my $entry_html = path('blog/entry/20170401.html')->slurp_utf8;
unlike($entry_html, qr{<ul class="paginate">}, 'entry no longer repeats the previous and next links above the article');
my @entry_pagers = $entry_html =~ m{<ul class="pager">(.*?)</ul>}sg;
is(scalar @entry_pagers, 1, 'entry has exactly one pager');
like($entry_pagers[0], qr{<a href="\Q$base\E/entry/20170121.html">Previous</a>}, 'bottom pager links to the previous entry');
like($entry_pagers[0], qr{<a href="\Q$base\E/entry/20170617.html">Next</a>}, 'bottom pager links to the next entry');
like($entry_html, qr{</article>.*?<ul class="pager">}s, 'pager is after the article');

my $member = elements('blog/members/adokoy001/index.html');
ok(
    scalar(grep { $_->{tag} eq 'meta' && ($_->{name} // '') eq 'viewport' } @$member),
    'member page sets a responsive viewport',
);
ok(
    scalar(grep { $_->{tag} eq 'table' && ($_->{class} // '') eq 'member-table' } @$member),
    'member page uses its own table styling',
);
ok(
    !scalar(grep { ($_->{href} // '') =~ /bootstrap\.min\.css/ } @$member),
    'member page does not load Bootstrap',
);

my $archive = elements('blog/archives.html');
my $archive_html = path('blog/archives.html')->slurp_utf8;
my @years = map { $_->{id} =~ /([0-9]{4})$/ ? $1 : () }
    grep { $_->{tag} eq 'h3' && ($_->{class} // '') eq 'archive-year-title' } @$archive;
is_deeply(\@years, [sort { $b <=> $a } @years], 'archive groups are ordered newest year first');
ok(@years > 1 && @years == scalar(keys %{ { map { $_ => 1 } @years } }), 'each archive year has one heading');

my @archive_links = map { $_->{href} }
    grep { $_->{tag} eq 'a' && ($_->{href} // '') =~ m{^\Q$base\E/entry/} } @$archive;
my ($home_sidebar) = path('blog/index.html')->slurp_utf8 =~ m{<ol class="sidebar-links" role="list">(.*?)</ol>}s;
my @sidebar_links = $home_sidebar =~ m{<a href="(\Q$base\E/entry/[^"]+)"}g;
ok(@sidebar_links > 0, 'home retains the archive sidebar');
is_deeply(\@archive_links, \@sidebar_links, 'archive shows every post exactly once and in source order');

my @archive_times = map { $_->{datetime} }
    grep { $_->{tag} eq 'time' && defined $_->{datetime} } @$archive;
is(scalar @archive_times, scalar @archive_links, 'each archive entry has a machine-readable date');
is_deeply(\@archive_times, [sort { $b cmp $a } @archive_times], 'archive entries are sorted newest first');
unlike($archive_html, qr{<h4>Archives</h4>}, 'archive page does not repeat the list in the sidebar');
ok(
    scalar(grep { ($_->{'aria-current'} // '') eq 'page' && ($_->{href} // '') eq "$base/archives.html" } @$archive),
    'archive navigation marks Archives as the current page',
);

my %tweet_cards = (
    'entry/20170617.html' => 4,
    'entry/20170401.html' => 12,
    'entry/20170121.html' => 7,
);
my ($latest_entry) = path('blog/index.html')->slurp_utf8
    =~ m{<h2 class="blog-post-title"><a href="\Q$base\E/(entry/[^"]+)"}s;
ok($latest_entry, 'home identifies the latest entry');
if ($latest_entry) {
    my $latest_elements = elements("blog/$latest_entry");
    $tweet_cards{'index.html'} = scalar grep {
        $_->{tag} eq 'figure' && ($_->{class} // '') eq 'tweet-card'
    } @$latest_elements;
}
for my $page (sort keys %tweet_cards) {
    my $page_elements = elements("blog/$page");
    my @cards = grep { $_->{tag} eq 'figure' && ($_->{class} // '') eq 'tweet-card' } @$page_elements;
    is(scalar @cards, $tweet_cards{$page}, "$page renders all archived posts as static cards");
    my @citations = grep { $_->{tag} eq 'figcaption' && ($_->{class} // '') eq 'tweet-card-attribution' } @$page_elements;
    is(scalar @citations, scalar @cards, "$page preserves the author and original post link");
}
for my $page (path('blog')->children(qr/\.html\z/), path('blog/entry')->children(qr/\.html\z/)) {
    my $page_elements = elements($page);
    my @framework = grep { ($_->{src} // $_->{href} // '') =~ m{/static/(?:css|js)/(?:bootstrap|jquery)[^/]*}i } @$page_elements;
    is(scalar @framework, 0, "$page does not reference Bootstrap or jQuery");
    my @widgets = grep {
        $_->{tag} eq 'script' && ($_->{src} // '') =~ m{^(?:https?:)?//platform\.(?:twitter|x)\.com/widgets\.js\b}i
    } @$page_elements;
    is(scalar @widgets, 0, "$page does not load the official widget");
}

my $article_5 = elements('blog/entry/20170617.html');
my @local_media = grep {
    $_->{tag} eq 'img' && ($_->{src} // '') =~ m{^\Q$base\E/static/tweets/}
} @$article_5;
ok(scalar(grep { ($_->{src} // '') eq "$base/static/tweets/876115309777768448-1.webp" } @local_media),
    'renders a verified original attachment as a local image');
for my $img (@local_media) {
    (my $local = $img->{src}) =~ s{^\Q$base\E}{blog};
    ok(-s $local, 'each rendered card image is in the generated site');
}
my $article_4 = elements('blog/entry/20170401.html');
ok(scalar(grep { ($_->{class} // '') eq 'tweet-card-link-preview' && ($_->{href} // '') eq 'https://t.co/SDbVZbK291' } @$article_4),
    'renders the archived public link preview');

ok(scalar(grep { ($_->{class} // '') eq 'tweet-card-x-link' && ($_->{href} // '') eq 'https://twitter.com/perlackline/status/876115309777768448' } @$article_5),
    'the top X icon links to the original post');
my $article_5_html = path('blog/entry/20170617.html')->slurp_utf8;
like($article_5_html, qr{<span class="tweet-card-stat-count">11</span> いいね},
    'rendered stats use the archived engagement snapshot');
like($article_5_html, qr{<strong>八雲アナグラ</strong><svg class="tweet-card-verified"}, 'the verified author has a badge next to their display name');
my @blue_badges = $article_5_html =~ m{<svg class="tweet-card-verified"}g;
is(scalar @blue_badges, 1, 'no badge is guessed for the other archived authors');
done_testing;
