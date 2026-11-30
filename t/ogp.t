use strict;
use warnings;
use utf8;
use Test::More;
use Path::Tiny;
use HTML::Parser;

local $ENV{PREVIEW_BASE_PATH} = '/pr-preview/pr-test';
system('daiku', 'site:preview_build') == 0 or die 'site preview build failed';

my $html = path('blog/entry/20170617.html')->slurp_utf8;
my %meta;
HTML::Parser->new(
    api_version => 3,
    start_h => [sub {
        my ($tag, $attr) = @_;
        return unless $tag eq 'meta';
        $meta{$attr->{property} // $attr->{name} // ''} = $attr->{content};
    }, 'tagname, attr'],
)->parse($html)->eof;

is($meta{'og:title'}, 'Okinawa.pm #5 を実施しました。', 'article title');
is($meta{'og:type'}, 'article', 'article type');
is($meta{'og:url'}, 'https://okinawa.pm.org/entry/20170617.html', 'canonical URL');
is($meta{'og:image'}, 'https://okinawa.pm.org/static/images/okinawapm.png', 'default thumbnail');
is($meta{'twitter:card'}, 'summary_large_image', 'large social card');
ok(defined $meta{'twitter:image'} && $meta{'twitter:image'} eq $meta{'og:image'}, 'social cards use the same image');

require './share/functions.pl';
is(
    og_image_url('https://okinawa.pm.org/', '/static/images/20261128/konshinkai-larry.jpg'),
    'https://okinawa.pm.org/static/images/20261128/konshinkai-larry.jpg',
    'article image path becomes an absolute URL',
);

done_testing;
