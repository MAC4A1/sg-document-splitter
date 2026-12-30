package com.salvogrima.idp;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;

import org.apache.pdfbox.Loader;
import org.apache.pdfbox.cos.COSName;
import org.apache.pdfbox.multipdf.Splitter;
import org.apache.pdfbox.pdmodel.PDDocument;
import org.apache.pdfbox.pdmodel.PDPage;

public final class PdfPages {

	private PdfPages() {
	}

	/** Splits a PDF into one single-page PDF per page, in page order. */
	public static List<byte[]> split(InputStream pdf) throws IOException {
		try (PDDocument source = Loader.loadPDF(pdf.readAllBytes())) {
			List<PDDocument> documents = new Splitter().split(source);
			try {
				List<byte[]> pages = new ArrayList<>(documents.size());
				for (PDDocument document : documents) {
					ByteArrayOutputStream out = new ByteArrayOutputStream();
					document.save(out);
					pages.add(out.toByteArray());
				}
				return pages;
			} finally {
				for (PDDocument document : documents) {
					document.close();
				}
			}
		}
	}

	/** Builds one PDF from the given pages of a PDF. Page numbers start at 1. */
	public static byte[] extract(InputStream pdf, List<Integer> pageNumbers) throws IOException {
		try (PDDocument source = Loader.loadPDF(pdf.readAllBytes()); PDDocument target = new PDDocument()) {
			for (Integer pageNumber : pageNumbers) {
				PDPage page = source.getPage(pageNumber - 1);
				PDPage imported = target.importPage(page);
				if (page.getResources() != null && !imported.getCOSObject().containsKey(COSName.RESOURCES)) {
					imported.setResources(page.getResources());
				}
			}
			ByteArrayOutputStream out = new ByteArrayOutputStream();
			target.save(out);
			return out.toByteArray();
		}
	}
}
