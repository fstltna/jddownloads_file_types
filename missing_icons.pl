#!/usr/bin/perl

# This tool scans all the entries in the phocadownloads database and reports
# files whose extension has no matching icon (icon-EXTENSION.png) in the
# Phoca Download mime icon directory.

use strict;
use warnings;
use DBI;


# No changes below here
my $VERSION="1.2.1";
my $DB_Owner="";
my $DB_Pswd="";
my $DB_Name="";
my $DB_Prefix="";
my $MimeIconDir = "/var/www/html/media/com_phocadownload/images/mime/64";
my $CONF_FILE="$ENV{HOME}/.scanphoca_missing_icon.txt";
my $FILEEDITOR = (defined $ENV{EDITOR} && $ENV{EDITOR} ne "") ? $ENV{EDITOR} : "vi";

# Get if they said a option
my $CMDOPTION = shift;

# Read in configuration options
if (! -f $CONF_FILE)
{
	my $DefaultConf = <<"END_MESSAGE";
DB_User	joomla
DB_Pswd	foobar
DB_DBName	joomla
DB_DBtblpfx	zzz_
MIME_ICON_DIR	$MimeIconDir
END_MESSAGE
	open (my $FH, ">", $CONF_FILE) or die "Could not create config file '$CONF_FILE' $!";
	print $FH $DefaultConf;
	close($FH);
	system("$FILEEDITOR $CONF_FILE");
	exit 0;
}

open(my $CONF, "<", $CONF_FILE) || die("Unable to read config file '$CONF_FILE': $!");
while (<$CONF>)
{
	s/\r?\n$//;		# chomp, also handles CRLF line endings
	next if ($_ eq "");
	my ($FIELD_TYPE, $FIELD_VALUE) = split(/\t/, $_, 2);
	if (! defined($FIELD_VALUE))
	{
		print "No tab-separated value for config line '$_'\n";
		next;
	}
	if    ($FIELD_TYPE eq "DB_User")       { $DB_Owner    = $FIELD_VALUE; }
	elsif ($FIELD_TYPE eq "DB_Pswd")       { $DB_Pswd     = $FIELD_VALUE; }
	elsif ($FIELD_TYPE eq "DB_DBName")     { $DB_Name     = $FIELD_VALUE; }
	elsif ($FIELD_TYPE eq "DB_DBtblpfx")   { $DB_Prefix   = $FIELD_VALUE; }
	elsif ($FIELD_TYPE eq "MIME_ICON_DIR") { $MimeIconDir = $FIELD_VALUE; }
	# Other lines (such as the old DOWNLOAD_DIR) are ignored
}
close($CONF);

print("missing icon report ($VERSION)\n");
print("===========================================\n");

if (defined $CMDOPTION)
{
	if ($CMDOPTION ne "prefs")
	{
		print "Unknown command line option: '$CMDOPTION'\nOnly allowed option is 'prefs'\n";
		exit 1;
	}
	system("$FILEEDITOR $CONF_FILE");
	exit 0;
}

# Build the set of extensions that have an icon: icon-EXTENSION.png
my %IconTypes;
opendir(my $DH, $MimeIconDir) or die "Can't open icon directory '$MimeIconDir': $!";
while (my $Entry = readdir($DH))
{
	if ($Entry =~ /^icon-(.+)\.png$/i)
	{
		$IconTypes{lc($1)} = 1;
	}
}
closedir($DH);

### The database handle
my $dbh = DBI->connect("DBI:mysql:database=$DB_Name;host=localhost",
                       $DB_Owner, $DB_Pswd)
	or die "Can't connect to database: $DBI::errstr\n";

my $DB_Table = $DB_Prefix . "phocadownload";

my $sth = $dbh->prepare("SELECT filename FROM $DB_Table WHERE filename <> ''");
$sth->execute or die $dbh->errstr;

my %NoIcon;		# extension => list of filenames without a matching icon
while (my $row = $sth->fetchrow_hashref)
{
	my $FileName = $row->{'filename'} // "";
	next if ($FileName eq "");

	# Extension = text after the last "." in the file's own name
	my ($BaseName) = $FileName =~ m{([^/]+)$};
	# Files with no extension are fine - skip them
	next if ($BaseName !~ /\.([^.]+)$/);
	my $Ext = lc($1);
	if (! exists $IconTypes{$Ext})
	{
		push @{ $NoIcon{$Ext} }, $FileName;
	}
}
$sth->finish;
$dbh->disconnect;

# Report extensions with no icon
print "File types with no icon in $MimeIconDir\n";
print "===========================================\n";
if (! %NoIcon)
{
	print "All file types have an icon\n";
}
else
{
	for my $Ext (sort keys %NoIcon)
	{
		my $Count = scalar @{ $NoIcon{$Ext} };
		print "icon-$Ext.png needed ($Count file" . ($Count == 1 ? "" : "s") . ")\n";
		print "\t$_\n" for sort @{ $NoIcon{$Ext} };
	}
}
exit(0);

