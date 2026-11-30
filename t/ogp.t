use strict;
use warnings;
use utf8;
use Test::More;
use Path::Tiny;
use HTML::Parser;

sub page_metadata {
    my ($file) = @_;
    my $html = path($file)->slurp_utf8;
    my %meta;
    HTML::Parser->new(
        api_version => 3,
        start_h => [sub {
            my ($tag, $attr) = @_;
            return unless $tag eq 'meta';
            $meta{$attr->{property} // $attr->{name} // ''} = $attr->{content};
        }, 'tagname, attr'],
    )->parse($html)->eof;
    my ($canonical) = $html =~ /<link rel="canonical" href="([^"]+)">/;
    return (\%meta, $canonical);
}

system('riji', 'publish', '--force') == 0 or die 'production build failed';
my ($production, $production_canonical) = page_metadata('blog/entry/20170617.html');
is($production_canonical, 'https://okinawa.pm.org/entry/20170617.html', 'production canonical URL');
is($production->{robots}, 'index, follow', 'production pages are indexable');
my ($home, $home_canonical) = page_metadata('blog/index.html');
is($home_canonical, 'https://okinawa.pm.org/', 'home canonical URL');
is($home->{robots}, 'index, follow', 'home is indexable');
my (undef, $archives_canonical) = page_metadata('blog/archives.html');
is($archives_canonical, 'https://okinawa.pm.org/archives.html', 'static article canonical URL');

local $ENV{PREVIEW_BASE_PATH} = '/pr-preview/pr-test';
system('daiku', 'site:preview_build') == 0 or die 'site preview build failed';
my ($meta, $canonical) = page_metadata('blog/entry/20170617.html');

is($meta->{'og:title'}, 'Okinawa.pm #5 を実施しました。', 'article title');
is($meta->{'og:type'}, 'article', 'article type');
is($meta->{'og:url'}, 'https://okinawa.pm.org/entry/20170617.html', 'Open Graph URL stays on production');
is($canonical, 'https://okinawa.pm.org/entry/20170617.html', 'preview canonical URL stays on production');
is($meta->{robots}, 'noindex, nofollow', 'preview pages are not indexable');
is($meta->{'og:image'}, 'https://okinawa.pm.org/pr-preview/pr-test/static/images/okinawapm.png', 'preview thumbnail URL');
is($meta->{'twitter:card'}, 'summary_large_image', 'large social card');
ok(defined $meta->{'twitter:image'} && $meta->{'twitter:image'} eq $meta->{'og:image'}, 'social cards use the same image');

require './share/functions.pl';
is(
    og_image_url('https://okinawa.pm.org/', '/static/images/20261128/konshinkai-larry.jpg'),
    'https://okinawa.pm.org/static/images/20261128/konshinkai-larry.jpg',
    'article image path becomes an absolute URL',
);
is(
    og_image_url('https://okinawa.pm.org/pr-preview/pr-test/', '/static/images/20261128/konshinkai-larry.jpg'),
    'https://okinawa.pm.org/pr-preview/pr-test/static/images/20261128/konshinkai-larry.jpg',
    'article image path stays inside the preview',
);

done_testing;
