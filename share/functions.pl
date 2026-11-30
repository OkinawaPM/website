use utf8;
use Digest::SHA qw(sha256_hex);
use HTML::Entities qw(decode_entities encode_entities);
use HTML::Parser ();
use JSON::PP ();
use Path::Tiny ();
use URI ();

sub site_url_for {
    my ($site_url, $path) = @_;
    $path =~ s{^/(?!/)}{};
    return URI->new_abs($path, $site_url)->as_string;
}

sub og_image_url {
    my ($site_url, $image_path) = @_;
    return site_url_for($site_url, $image_path || '/static/images/okinawapm.png');
}

sub blog_css_url {
    my ($base_dir) = @_;
    my $blog_css_file = Path::Tiny::path($base_dir, 'share', 'static', 'blog.css');
    my $version = substr(sha256_hex($blog_css_file->slurp_raw), 0, 12);
    return "/static/blog.css?v=$version";
}

sub archive_years {
    my ($entries) = @_;
    my @groups;
    for my $entry (@$entries) {
        my $published = $entry->published_at;
        my $year = $published->strftime('%Y');
        push @groups, { year => $year, entries => [] }
            if !@groups || $groups[-1]{year} ne $year;
        push @{ $groups[-1]{entries} }, {
            date => $published->strftime('%Y-%m-%d'),
            month_day => $published->strftime('%m/%d'),
            path => $entry->site_path,
            title => $entry->title,
        };
    }
    return \@groups;
}

sub autolink {
    my ($html) = @_;
    return '' unless defined $html;

    my %skip_tag = map { $_ => 1 } qw(a code pre script style textarea);
    my $skip_depth = 0;
    my $out = '';

    my $p = HTML::Parser->new(
        api_version => 3,
        start_h => [sub {
            my ($tag, $text) = @_;
            $skip_depth++ if $skip_tag{lc $tag};
            $out .= $text;
        }, 'tagname, text'],
        end_h => [sub {
            my ($tag, $text) = @_;
            $skip_depth-- if $skip_tag{lc $tag} && $skip_depth > 0;
            $out .= $text;
        }, 'tagname, text'],
        text_h => [sub {
            my ($text) = @_;
            if ($skip_depth == 0) {
                $text =~ s{(https?://(?:(?!&(?:quot|apos|lt|gt|#3[49]|#x2[27]);)[A-Za-z0-9\-._~:/?#\[\]\@!\$&'()*+,;=%])+)}{
                    my $url = $1;
                    my $trail = '';
                    while ($url =~ s/([.,;:!?)])$//) {
                        my $ch = $1;
                        if ($ch eq ';' && $url =~ /&(?:amp|[A-Za-z0-9#]+)$/) {
                            $url .= $ch;
                            last;
                        }
                        if ($ch eq ')' && (() = $url =~ /\(/g) > (() = $url =~ /\)/g)) {
                            $url .= $ch;
                            last;
                        }
                        $trail = $ch . $trail;
                    }
                    qq{<a href="$url">$url</a>$trail};
                }ge;
            }
            $out .= $text;
        }, 'text'],
        default_h => [sub {
            my ($text) = @_;
            $out .= $text;
        }, 'text'],
    );
    $p->parse($html);
    $p->eof;
    return $out;
}

sub _tweet_escape {
    return encode_entities($_[0] // '', q{<>&"'});
}

sub _tweet_asset_path {
    my ($path) = @_;
    return defined $path && !ref $path
        && $path =~ m{\A/static/tweets/[A-Za-z0-9_-]+\.webp\z}
        ? $path : undef;
}

my %tweet_assets_cache;
sub _tweet_assets {
    my ($base_dir) = @_;
    return {} unless defined $base_dir;
    return $tweet_assets_cache{$base_dir} if exists $tweet_assets_cache{$base_dir};
    my $file = Path::Tiny::path($base_dir, 'share', 'tweet-media.json');
    return $tweet_assets_cache{$base_dir} = $file->is_file
        ? JSON::PP->new->utf8->decode($file->slurp_raw) : {};
}

sub _render_tweet_gallery {
    my ($media) = @_;
    my @images = grep {
        ref $_ eq 'HASH' && _tweet_asset_path($_->{src})
            && ($_->{width} // '') =~ /\A[1-9][0-9]{0,4}\z/
            && ($_->{height} // '') =~ /\A[1-9][0-9]{0,4}\z/
    } @{ ref $media eq 'ARRAY' ? $media : [] };
    return '' unless @images;

    my $count = @images;
    my $many = $count > 1;
    my $class = $many ? 'tweet-card-gallery is-scrollable' : 'tweet-card-gallery';
    my $region = $many ? q{ tabindex="0" aria-label="投稿の添付画像。横にスクロールできます"} : '';
    my $out = '<div class="tweet-card-attachments">'
        . '<div class="tweet-card-media-caption"><span>添付画像 ' . $count . '枚</span>'
        . ($many ? '<span aria-hidden="true">横にスクロール →</span>' : '')
        . '</div>'
        . qq{<ul class="$class" role="list"$region>};
    for my $index (0 .. $#images) {
        my $m = $images[$index];
        my $alt = _tweet_escape($m->{alt} || ('添付画像 ' . ($index + 1)));
        $out .= qq{<li><a href="$m->{src}" class="tweet-card-image-link">}
            . qq{<img src="$m->{src}" width="$m->{width}" height="$m->{height}" alt="$alt" loading="lazy" decoding="async"></a></li>};
    }
    return $out . '</ul></div>';
}

sub _render_tweet_link {
    my ($link, $body) = @_;
    return '' unless ref $link eq 'HASH' && defined $link->{url}
        && $link->{url} =~ m{\Ahttps://t\.co/[A-Za-z0-9]+\z}
        && index($body, qq{href="$link->{url}"}) >= 0
        && defined $link->{title} && defined $link->{domain};
    my $image = ref $link->{image} eq 'HASH' ? _tweet_asset_path($link->{image}{src}) : undef;
    my $picture = $image ? qq{<img src="$image" alt="" loading="lazy" decoding="async">} : '';
    my $hostname = _tweet_escape($link->{domain});
    my $title = _tweet_escape($link->{title});
    my $description = _tweet_escape($link->{description});
    return qq{<a class="tweet-card-link-preview" href="$link->{url}">$picture}
        . qq{<span class="tweet-card-link-text"><small>$hostname</small><strong>$title</strong>}
        . ($description ne '' ? qq{<span>$description</span>} : '')
        . qq{</span></a>};
}

# Adapted from astro-tweet-card's Header, Info and Actions (MIT).
# See static/licenses/astro-tweet-card.txt for the upstream notice.
my $tweet_x_icon = q{<svg class="tweet-card-x-logo" viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="M18.244 2.25h3.308l-7.227 8.26 8.502 11.24H16.17l-5.214-6.817L4.99 21.75H1.68l7.73-8.835L1.254 2.25H8.08l4.713 6.231zm-1.161 17.52h1.833L7.084 4.126H5.117z"></path></svg>};

my $tweet_info = q{<a class="tweet-card-privacy-link" href="https://help.x.com/en/x-for-websites-ads-info-and-privacy" target="_blank" rel="noopener noreferrer" aria-label="Xの広告とプライバシーについて"><svg class="tweet-card-info-icon" viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="M13.5 8.5c0 .83-.67 1.5-1.5 1.5s-1.5-.67-1.5-1.5S11.17 7 12 7s1.5.67 1.5 1.5zM13 17v-5h-2v5h2zm-1 5.25c5.66 0 10.25-4.59 10.25-10.25S17.66 1.75 12 1.75 1.75 6.34 1.75 12 6.34 22.25 12 22.25zM20.25 12c0 4.56-3.69 8.25-8.25 8.25S3.75 16.56 3.75 12 7.44 3.75 12 3.75s8.25 3.69 8.25 8.25z"></path></svg></a>};

my $tweet_verified_icon = q{<svg class="tweet-card-verified" viewBox="0 0 24 24" role="img" aria-label="Xの青バッジ" focusable="false"><path d="M22.25 12c0-1.43-.88-2.67-2.19-3.34.46-1.39.2-2.9-.81-3.91s-2.52-1.27-3.91-.81c-.66-1.31-1.91-2.19-3.34-2.19s-2.67.88-3.33 2.19c-1.4-.46-2.91-.2-3.92.81s-1.26 2.52-.8 3.91c-1.31.67-2.2 1.91-2.2 3.34s.89 2.67 2.2 3.34c-.46 1.39-.21 2.9.8 3.91s2.52 1.26 3.91.81c.67 1.31 1.91 2.19 3.34 2.19s2.68-.88 3.34-2.19c1.39.45 2.9.2 3.91-.81s1.27-2.52.81-3.91c1.31-.67 2.19-1.91 2.19-3.34zm-11.71 4.2L6.8 12.46l1.41-1.42 2.26 2.26 4.8-5.23 1.47 1.36-6.2 6.77z"></path></svg>};

sub _tweet_stat {
    my ($count, $label) = @_;
    return qq{<span class="tweet-card-action-stat"><span aria-hidden="true">—</span><span class="visually-hidden">不明：</span>$label</span>}
        unless defined $count && !ref $count && $count =~ /\A[0-9]{1,12}\z/;
    my $shown = $count >= 1_000_000 ? sprintf('%.1fM', $count / 1_000_000)
        : $count >= 1_000 ? sprintf('%.1fK', $count / 1_000) : $count;
    return qq{<span class="tweet-card-action-stat"><span class="tweet-card-stat-count">$shown</span> $label</span>};
}

sub _render_tweet_card {
    my ($inner, $assets) = @_;
    # Twitter's archived snippet puts the byline and status link after
    # the final paragraph. Preserve unfamiliar snippets without guessing.
    my ($body, $credit) = $inner =~ m{\A(\s*<p\b.*</p>)(.*)\z}is;
    $body //= $inner;
    my $head = qq{<div class="tweet-card-header"><span class="tweet-card-x-link" role="img" aria-label="X">$tweet_x_icon</span></div>};
    my $footer = defined $credit && $credit =~ /\S/
        ? qq{<figcaption class="tweet-card-attribution">$credit</figcaption>} : '';
    my ($gallery, $link_preview) = ('', '');
    if (defined $credit && $credit =~ m{\A\s*(?:&mdash;|&#8212;|\x{2014})\s*(.*?)\s*\(\@([A-Za-z0-9_]+)\)\s*<a\s+href="(https://(?:twitter|x)\.com/[A-Za-z0-9_]+/status/([0-9]+))"\s*>([^<]+)</a>\s*\z}is) {
        my ($name, $handle, $status, $id, $date) = ($1, $2, $3, $4, $5);
        $name = decode_entities($name);
        my $display_name = _tweet_escape($name);
        $date = _tweet_escape(decode_entities($date));
        my $entry = $assets->{$id} // {};
        my $avatar = ref $entry->{avatar} eq 'HASH' ? _tweet_asset_path($entry->{avatar}{src}) : undef;
        my $initial = _tweet_escape(uc substr($handle, 0, 2));
        my $badge = $avatar
            ? qq{<img class="tweet-card-avatar" src="$avatar" alt="" width="42" height="42" loading="lazy" decoding="async">}
            : qq{<span class="tweet-card-avatar tweet-card-initials" aria-hidden="true">$initial</span>};
        my $verified = JSON::PP::is_bool($entry->{blue_verified}) && $entry->{blue_verified}
            ? $tweet_verified_icon : '';
        $head = '<div class="tweet-card-header">'
            . $badge
            . qq{<div class="tweet-card-author"><span class="tweet-card-author-row"><strong>$display_name</strong>$verified</span><span class="tweet-card-handle">\@$handle</span></div>}
            . qq{<a href="$status" class="tweet-card-x-link" aria-label="Xで元の投稿を見る">$tweet_x_icon</a></div>};
        $gallery = _render_tweet_gallery($entry->{media});
        $link_preview = _render_tweet_link($entry->{link}, $body);
        if ($link_preview ne '') {
            my $url = $entry->{link}{url};
            $body =~ s{<a href="\Q$url\E">\Q$url\E</a>}{}g;
        }
        # Older widget snippets sometimes jam several links together.
        $body =~ s{</a>(?=<a\b)}{</a> }gi;
        if ($gallery ne '') {
            $body =~ s{<a\b[^>]*>pic\.twitter\.com/[A-Za-z0-9]+</a>}{}gi;
        }
        my $engagement = $entry->{engagement} // {};
        $footer = qq{<figcaption class="tweet-card-attribution">}
            . qq{<div class="tweet-card-info"><a href="$status" class="tweet-card-date">$date</a>$tweet_info</div>}
            . q{<div class="tweet-card-actions">}
            . _tweet_stat($engagement->{replies}, 'リプライ')
            . _tweet_stat($engagement->{likes}, 'いいね')
            . qq{<a href="$status" class="tweet-card-source" aria-label="Xで元の投稿を見る">Xで見る</a></div></figcaption>};
    }
    return qq{<figure class="tweet-card">\n$head\n<blockquote>$body</blockquote>\n$gallery\n$link_preview\n$footer\n</figure>};
}

# Preserve the article's archived text and links without fetching a live post.
# HTML::Parser locates whole elements; untouched markup stays byte-for-byte
# identical, including escaped examples of an embed in code blocks.
sub static_tweet_cards {
    my ($html, $assets) = @_;
    return '' unless defined $html;
    $assets //= {};

    my @replacements;
    my $capture;
    HTML::Parser->new(
        api_version => 3,
        start_h => [sub {
            my ($tag, $attrs, $offset, $length) = @_;
            if ($capture) {
                $capture->{depth}++ if $capture->{tag} eq $tag;
                return;
            }
            my $is_tweet = $tag eq 'blockquote'
                && grep { $_ eq 'twitter-tweet' } split /\s+/, ($attrs->{class} // '');
            my $is_widget = $tag eq 'script'
                && ($attrs->{src} // '') =~ m{\A(?:https?:)?//platform\.(?:twitter|x)\.com/widgets\.js(?:[?#].*)?\z}i;
            return unless $is_tweet || $is_widget;
            $capture = {
                tag => $tag, depth => 1, start => $offset, body_start => $offset + $length,
            };
        }, 'tagname, attr, offset, length'],
        end_h => [sub {
            my ($tag, $offset, $length) = @_;
            return unless $capture && $capture->{tag} eq $tag;
            return if --$capture->{depth};
            my $replacement = '';
            if ($tag eq 'blockquote') {
                my $inner = substr($html, $capture->{body_start}, $offset - $capture->{body_start});
                $replacement = _render_tweet_card($inner, $assets);
            }
            push @replacements, [$capture->{start}, $offset + $length - $capture->{start}, $replacement];
            undef $capture;
        }, 'tagname, offset, length'],
    )->parse($html)->eof;

    for my $range (reverse @replacements) {
        substr($html, $range->[0], $range->[1], $range->[2]);
    }
    return $html;
}

sub render_article_html {
    my ($html, $base_dir) = @_;
    return static_tweet_cards(autolink($html), _tweet_assets($base_dir));
}

1;
