require "rails_helper"

RSpec.describe KantanPress::ImageType do
  def type_of(bytes) = described_class.call(bytes)

  it "knows each type from the file's own first bytes" do
    expect(type_of(jpeg_bytes)).to eq("image/jpeg")
    expect(type_of(png_bytes)).to eq("image/png")
    expect(type_of(gif_bytes)).to eq("image/gif")
    expect(type_of(gif_bytes.sub("GIF89a", "GIF87a"))).to eq("image/gif")
    expect(type_of(webp_bytes)).to eq("image/webp")
    expect(type_of(avif_bytes)).to eq("image/avif")
    expect(type_of(svg_bytes)).to eq("image/svg+xml")
  end

  # An encoder can put a general brand first and name AVIF among the others.
  it "finds AVIF anywhere in the list of brands" do
    expect(type_of(avif_bytes(brands: %w[mif1 miaf avif]))).to eq("image/avif")
    expect(type_of(avif_bytes(brands: %w[avis avif]))).to eq("image/avif")
  end

  it "does not take the photo of an iPhone, which is built the same way, for one" do
    expect(type_of(avif_bytes(brands: %w[heic mif1 heic]))).to be_nil
  end

  describe "an SVG" do
    it "can start with what an editor puts before the picture" do
      prolog = %(\uFEFF<?xml version="1.0" encoding="UTF-8" standalone="no"?>\n<!-- Made with Inkscape -->\n)

      expect(type_of(prolog.b + svg_bytes)).to eq("image/svg+xml")
    end

    it "can have a doctype with entities, as Illustrator writes" do
      doctype = %(<!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd" ) +
                %([ <!ENTITY ns_svg "http://www.w3.org/2000/svg"> ]>)

      expect(type_of("#{doctype}<svg xmlns=\"&ns_svg;\"></svg>".b)).to eq("image/svg+xml")
    end

    # "Does it contain <svg" is true for a page that only mentions one.
    it "is the whole file, not a part of a page" do
      expect(type_of("<html><body><svg></svg><script>alert(1)</script></body></html>")).to be_nil
      expect(type_of("<!-- <svg> --><p>Not a picture</p>")).to be_nil
      expect(type_of("<svg><p>never closed</svg>")).to be_nil
    end
  end

  it "answers nil for everything else" do
    [ "", "x", "<!doctype html><title>Hi</title>", "%PDF-1.7", "RIFF\x24\x00\x00\x00WAVEfmt ".b, "\xFF\xD8".b,
      "  #{gif_bytes}".b, "GIF86a", "\x00" * 64 ].each do |bytes|
      expect(type_of(bytes)).to be_nil, "took #{bytes[0, 12].inspect} for #{type_of(bytes)}"
    end
  end

  # A request hands the bytes over as binary, a file read as text does not.
  it "reads the bytes whatever encoding the string says it has" do
    expect(type_of(png_bytes.dup.force_encoding("UTF-8"))).to eq("image/png")
    expect(type_of(svg_bytes.dup.force_encoding("UTF-8"))).to eq("image/svg+xml")
  end
end
