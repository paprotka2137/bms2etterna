#include "Etterna/Globals/global.h"
#include "NotesLoaderOJN.h"
#include "NotesLoader.h"
#include "Etterna/Models/Misc/GameConstantsAndTypes.h"
#include "Etterna/Models/Misc/NoteTypes.h"
#include "Etterna/Models/Misc/TimingData.h"
#include "Etterna/Models/NoteData/NoteData.h"
#include "Etterna/Models/Songs/Song.h"
#include "Etterna/Models/StepsAndStyles/Steps.h"
#include "Etterna/Singletons/GameManager.h"
#include "Etterna/Singletons/GameState.h"
#include "Etterna/Models/HighScore/HighScore.h"
#include "Etterna/Models/Misc/PlayerOptions.h"
#include "Etterna/Models/Misc/PlayerState.h"
#include "Core/Services/Locator.hpp"
#include "RageUtil/File/RageFile.h"
#include "RageUtil/File/RageFileManager.h"
#include "RageUtil/File/RageFileDriver.h"
#include "RageUtil/File/RageFileDriverMemory.h"
#include "RageUtil/Utils/RageUtil_FileDB.h"
#include "RageUtil/Utils/RageUtil.h"

#include <algorithm>
#ifdef _WIN32
#include <windows.h>
#else
#include <iconv.h>
#endif
#include <cmath>
#include <cstdint>
#include <cstring>
#include <cctype>
#include <future>
#include <list>
#include <map>
#include <memory>
#include <mutex>
#include <set>

/* O2Jam charts.
 *
 * The .ojn holds a 300 byte header and up to three charts (EX, NX, HX). Each
 * chart is a list of packages: int measure, short channel, short count, then
 * count events spread evenly over the measure. Channel 0 is the measure
 * length (float), 1 a bpm change (float), 2-8 the seven lanes and anything
 * above that background samples. A note event is short sample, byte
 * volume/pan, byte type; sample 0 means no event, type 2 starts a long note
 * and type 3 ends it, and type bit 4 selects the ogg half of the bank.
 *
 * The .ojm is the sample bank, in one of three layouts: M30 (ogg, maybe xor'd
 * with "nami" or "0412"), OMC (wav + ogg, wav scrambled) and OJM (same as OMC
 * without the scrambling). Sample ids are 0-999 for wav and 1000+ for ogg, the
 * same numbers the notes use. Layouts follow open2jam's parsers. */

namespace {

const std::string SAMPLE_DIR = "_o2jam/";
const int HEADER_SIZE = 300;
// samples smaller than this are keysounds, not a backing track
const int BACKING_TRACK_MIN_BYTES = 256 * 1024;
// the same for samples that aren't compressed
const int BACKING_TRACK_MIN_BYTES_WAV = 2 * 1024 * 1024;
// bpms at or above this take no measurable time: a warp, not a bpm
const float WARP_BPM = 1000000.f;
const char* GENRES[] = { "Ballad", "Rock",	   "Dance",		  "Techno",
						 "Hip-hop", "Soul/R&B", "Jazz",		  "Funk",
						 "Classical", "Traditional", "Etc" };

template<typename T>
T
Get(const std::string& d, size_t off)
{
	T v{};
	if (off + sizeof(T) <= d.size())
		memcpy(&v, d.data() + off, sizeof(T));
	return v;
}

std::string
GetStr(const std::string& d, size_t off, size_t len)
{
	if (off >= d.size())
		return "";
	auto s = d.substr(off, std::min(len, d.size() - off));
	const auto nul = s.find('\0');
	if (nul != std::string::npos)
		s.resize(nul);
	return s;
}

bool
ReadWholeFile(const std::string& path, std::string& out)
{
	RageFile f;
	if (!f.Open(path, RageFile::READ))
		return false;
	out.clear();
	return f.Read(out, f.GetFileSize()) >= 0;
}

// len bytes from off on, or as many as there are
std::string
ReadAt(RageFile& f, int64_t off, int64_t len)
{
	std::string s;
	if (f.Seek(static_cast<int>(off)) == static_cast<int>(off))
		f.Read(s, static_cast<int>(len));
	return s;
}

struct OJNHeader
{
	int songId = 0;
	int genre = 0;
	float bpm = 120.f;
	int level[3] = { 0, 0, 0 };
	std::string title, artist, noter, ojmFile;
	int coverSize = 0;
	int bmpSize = 0;
	int noteOffset[4] = { 0, 0, 0, 0 }; // [3] is the cover offset
};

// d is the file, or just its header: then size is the size of the file
bool
ParseHeader(const std::string& d, OJNHeader& h, int size = -1)
{
	if (d.size() < HEADER_SIZE || d.compare(4, 4, std::string("ojn\0", 4)) != 0)
		return false;
	h.songId = Get<int32_t>(d, 0);
	h.genre = Get<int32_t>(d, 12);
	h.bpm = Get<float>(d, 16);
	for (int i = 0; i < 3; i++)
		h.level[i] = Get<int16_t>(d, 20 + 2 * i);
	h.bmpSize = Get<int32_t>(d, 100);
	h.title = GetStr(d, 108, 64);
	h.artist = GetStr(d, 172, 32);
	h.noter = GetStr(d, 204, 32);
	h.ojmFile = GetStr(d, 236, 32);
	h.coverSize = Get<int32_t>(d, 268);
	for (int i = 0; i < 4; i++)
		h.noteOffset[i] = Get<int32_t>(d, 284 + 4 * i);
	if (size < 0)
		size = static_cast<int>(d.size());
	for (int i = 0; i < 4; i++)
		h.noteOffset[i] = std::clamp(h.noteOffset[i], HEADER_SIZE, size);
	return true;
}

bool
HasCover(const OJNHeader& h, int64_t ojnSize)
{
	return h.coverSize > 0 &&
		   static_cast<int64_t>(h.noteOffset[3]) + h.coverSize <= ojnSize;
}

// a chart's raw package block
std::string
ChartBlock(const std::string& d, const OJNHeader& h, int diff)
{
	const auto start = h.noteOffset[diff];
	const auto end = h.noteOffset[diff + 1];
	if (end <= start)
		return "";
	return d.substr(start, end - start);
}

/* O2Jam text is EUC-KR (CP949). The engine's own ConvertString does nothing
 * on Linux, so convert here; whatever still isn't UTF-8 keeps only ASCII. */
void
KoreanToUtf8(std::string& s)
{
	if (s.empty() || utf8_is_valid(s))
		return;
	std::string out;
#ifdef _WIN32
	const auto wlen = MultiByteToWideChar(
	  949, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
	if (wlen > 0) {
		std::wstring w(wlen, L'\0');
		MultiByteToWideChar(
		  949, 0, s.data(), static_cast<int>(s.size()), w.data(), wlen);
		const auto len = WideCharToMultiByte(
		  CP_UTF8, 0, w.data(), wlen, nullptr, 0, nullptr, nullptr);
		out.resize(std::max(len, 0));
		WideCharToMultiByte(
		  CP_UTF8, 0, w.data(), wlen, out.data(), len, nullptr, nullptr);
	}
#else
	auto cd = iconv_open("UTF-8", "CP949");
	if (cd == reinterpret_cast<iconv_t>(-1))
		cd = iconv_open("UTF-8", "EUC-KR");
	if (cd != reinterpret_cast<iconv_t>(-1)) {
		std::string in = s;
		out.resize(in.size() * 4 + 4);
		char* pin = in.data();
		char* pout = out.data();
		size_t inLeft = in.size();
		size_t outLeft = out.size();
		if (iconv(cd, &pin, &inLeft, &pout, &outLeft) == static_cast<size_t>(-1))
			out.clear();
		else
			out.resize(out.size() - outLeft);
		iconv_close(cd);
	}
#endif
	if (!out.empty() && utf8_is_valid(out)) {
		s = out;
		return;
	}
	out.clear();
	for (const auto c : s)
		if (static_cast<unsigned char>(c) < 0x80)
			out += c;
	s = out;
}

/* ---- sample bank ---- */

// where a sample is in its bank
struct OJMSample
{
	int id;
	int64_t offset;
	int64_t size;
	int64_t wavHeader = -1; // a wav's format; without one it's an ogg
	const char* mask = nullptr; // four bytes an ogg is xor'd with
};

const uint8_t REARRANGE_TABLE[] = {
	0x10, 0x0E, 0x02, 0x09, 0x04, 0x00, 0x07, 0x01, 0x06, 0x08, 0x0F, 0x0A,
	0x05, 0x0C, 0x03, 0x0D, 0x0B, 0x07, 0x02, 0x0A, 0x0B, 0x03, 0x05, 0x0D,
	0x08, 0x04, 0x00, 0x0C, 0x06, 0x0F, 0x0E, 0x10, 0x01, 0x09, 0x0C, 0x0D,
	0x03, 0x00, 0x06, 0x09, 0x0A, 0x01, 0x07, 0x08, 0x10, 0x02, 0x0B, 0x0E,
	0x04, 0x0F, 0x05, 0x08, 0x03, 0x04, 0x0D, 0x06, 0x05, 0x0B, 0x10, 0x02,
	0x0C, 0x07, 0x09, 0x0A, 0x0F, 0x0E, 0x00, 0x01, 0x0F, 0x02, 0x0C, 0x0D,
	0x00, 0x04, 0x01, 0x05, 0x07, 0x03, 0x09, 0x10, 0x06, 0x0B, 0x0A, 0x08,
	0x0E, 0x00, 0x04, 0x0B, 0x10, 0x0F, 0x0D, 0x0C, 0x06, 0x05, 0x07, 0x01,
	0x02, 0x03, 0x08, 0x09, 0x0A, 0x0E, 0x03, 0x10, 0x08, 0x07, 0x06, 0x09,
	0x0E, 0x0D, 0x00, 0x0A, 0x0B, 0x04, 0x05, 0x0C, 0x02, 0x01, 0x0F, 0x04,
	0x0E, 0x10, 0x0F, 0x05, 0x08, 0x07, 0x0B, 0x00, 0x01, 0x06, 0x02, 0x0C,
	0x09, 0x03, 0x0A, 0x0D, 0x06, 0x0D, 0x0E, 0x07, 0x10, 0x0A, 0x0B, 0x00,
	0x01, 0x0C, 0x0F, 0x02, 0x03, 0x08, 0x09, 0x04, 0x05, 0x0A, 0x0C, 0x00,
	0x08, 0x09, 0x0D, 0x03, 0x04, 0x05, 0x10, 0x0E, 0x0F, 0x01, 0x02, 0x0B,
	0x06, 0x07, 0x05, 0x06, 0x0C, 0x04, 0x0D, 0x0F, 0x07, 0x0E, 0x08, 0x01,
	0x09, 0x02, 0x10, 0x0A, 0x0B, 0x00, 0x03, 0x0B, 0x0F, 0x04, 0x0E, 0x03,
	0x01, 0x00, 0x02, 0x0D, 0x0C, 0x06, 0x07, 0x05, 0x10, 0x09, 0x08, 0x0A,
	0x03, 0x02, 0x01, 0x00, 0x04, 0x0C, 0x0D, 0x0B, 0x10, 0x05, 0x06, 0x0F,
	0x0E, 0x07, 0x09, 0x0A, 0x08, 0x09, 0x0A, 0x00, 0x07, 0x08, 0x06, 0x10,
	0x03, 0x04, 0x01, 0x02, 0x05, 0x0B, 0x0E, 0x0F, 0x0D, 0x0C, 0x0A, 0x06,
	0x09, 0x0C, 0x0B, 0x10, 0x07, 0x08, 0x00, 0x0F, 0x03, 0x01, 0x02, 0x05,
	0x0D, 0x0E, 0x04, 0x0D, 0x00, 0x01, 0x0E, 0x02, 0x03, 0x08, 0x0B, 0x07,
	0x0C, 0x09, 0x05, 0x0A, 0x0F, 0x04, 0x06, 0x10, 0x01, 0x0E, 0x02, 0x03,
	0x0D, 0x0B, 0x07, 0x00, 0x08, 0x0C, 0x09, 0x06, 0x0F, 0x10, 0x05, 0x0A,
	0x04, 0x00
};

void
Rearrange(std::string& buf)
{
	const auto length = buf.size();
	auto key = ((length % 17) << 4) + (length % 17);
	const auto blockSize = length / 17;
	const auto encoded = buf;
	for (size_t block = 0; block < 17; block++, key++) {
		if (key >= sizeof(REARRANGE_TABLE))
			break;
		memcpy(&buf[blockSize * REARRANGE_TABLE[key]],
			   &encoded[blockSize * block],
			   blockSize);
	}
}

// the key carries over from one sample to the next
struct AccXor
{
	int keybyte = 0xFF;
	int counter = 0;
	void Apply(std::string& buf)
	{
		for (auto& c : buf) {
			const auto temp = static_cast<uint8_t>(c);
			if (((keybyte << counter) & 0x80) != 0)
				c = static_cast<char>(~temp);
			if (++counter > 7) {
				counter = 0;
				keybyte = temp;
			}
		}
	}
};

std::string
WavFile(const std::string& hdr, const std::string& pcm)
{
	auto put16 = [](std::string& s, uint16_t v) {
		s.append(reinterpret_cast<const char*>(&v), 2);
	};
	auto put32 = [](std::string& s, uint32_t v) {
		s.append(reinterpret_cast<const char*>(&v), 4);
	};
	std::string w = "RIFF";
	put32(w, static_cast<uint32_t>(36 + pcm.size()));
	w += "WAVEfmt ";
	put32(w, 16);
	put16(w, Get<uint16_t>(hdr, 32)); // format
	put16(w, Get<uint16_t>(hdr, 34)); // channels
	put32(w, Get<uint32_t>(hdr, 36)); // sample rate
	put32(w, Get<uint32_t>(hdr, 40)); // byte rate
	put16(w, Get<uint16_t>(hdr, 44)); // block align
	put16(w, Get<uint16_t>(hdr, 46)); // bits per sample
	w += "data";
	put32(w, static_cast<uint32_t>(pcm.size()));
	w += pcm;
	return w;
}

/* Lists the samples of a bank. Only their headers are read: a bank is a few MB
 * and this is asked for every song. */
bool
ListOJM(RageFile& f, bool& scrambled, std::vector<OJMSample>& out)
{
	// sizes in a broken bank can be anything, also negative
	const int64_t end = f.GetFileSize();
	const auto head = ReadAt(f, 0, 20);
	if (head.size() < 20)
		return false;
	const auto sig = head.substr(0, 4);

	if (sig == std::string("M30\0", 4)) {
		const auto encryption = Get<int32_t>(head, 8);
		const auto count = Get<int32_t>(head, 12);
		const char* mask = encryption == 16	  ? "nami"
						   : encryption == 32 ? "0412"
											  : nullptr;
		int64_t off = 28;
		for (int i = 0; i < count && off + 52 <= end; i++) {
			const auto h = ReadAt(f, off, 52);
			const auto size = Get<int32_t>(h, 32);
			const auto codec = Get<int16_t>(h, 36);
			// the top bit marks a background sample too, also with codec 5
			// (Croatian Rhapsody Remix, o2ma176: its song shared id 0)
			const auto background =
			  codec == 0 || (Get<uint32_t>(h, 40) & 0x80000000u) != 0;
			const auto ref = Get<int16_t>(h, 44);
			off += 52;
			if (size < 0 || off + size > end)
				break;
			out.push_back({ background ? 1000 + ref : ref, off, size, -1, mask });
			off += size;
		}
		return true;
	}

	if (sig == std::string("OMC\0", 4) || sig == std::string("OJM\0", 4)) {
		scrambled = sig[1] == 'M';
		const int64_t oggStart = Get<int32_t>(head, 12);
		const auto oggEnd =
		  std::min(static_cast<int64_t>(Get<int32_t>(head, 16)), end);
		int64_t off = 20;
		int id = 0;
		while (off < oggStart && off + 56 <= end) {
			const auto header = off;
			const int64_t size = Get<int32_t>(ReadAt(f, off, 56), 52);
			off += 56;
			if (size < 0)
				break;
			if (size > 0 && off + size <= end)
				out.push_back({ id, off, size, header });
			id++;
			off += size;
		}
		id = 1000;
		off = std::max(off, oggStart);
		while (off + 36 <= oggEnd) {
			const int64_t size = Get<int32_t>(ReadAt(f, off, 36), 32);
			off += 36;
			if (size < 0 || off + size > end)
				break;
			if (size > 0)
				out.push_back({ id, off, size });
			id++;
			off += size;
		}
		return true;
	}
	return false;
}

std::string
SampleFileName(const OJMSample& s)
{
	return SAMPLE_DIR + ssprintf("%04d.%s", s.id, s.wavHeader < 0 ? "ogg" : "wav");
}

/* A stretch of another file, as a file of its own. Nothing is read before it's
 * asked for, so music streams out of a bank like it does out of an .ogg. */
class RageFileObjPart : public RageFileObj
{
  public:
	RageFileObjPart(RageFileBasic* file, int offset, int size, const char* mask)
	  : m_File(file)
	  , m_Offset(offset)
	  , m_Size(size)
	  , m_Mask(mask)
	{
	}
	RageFileObjPart(const RageFileObjPart& cpy)
	  : RageFileObj(cpy)
	  , m_File(cpy.m_File->Copy())
	  , m_Offset(cpy.m_Offset)
	  , m_Size(cpy.m_Size)
	  , m_Pos(cpy.m_Pos)
	  , m_Mask(cpy.m_Mask)
	{
	}
	RageFileObjPart& operator=(const RageFileObjPart&) = delete;
	RageFileObjPart* Copy() const override { return new RageFileObjPart(*this); }
	int GetFileSize() const override { return m_Size; }

  protected:
	int SeekInternal(int offset) override
	{
		m_Pos = std::clamp(offset, 0, m_Size);
		return m_Pos;
	}
	int ReadInternal(void* buffer, size_t bytes) override
	{
		bytes = std::min(bytes, static_cast<size_t>(m_Size - m_Pos));
		if (bytes == 0)
			return 0;
		auto got = m_File->Seek(m_Offset + m_Pos);
		if (got != -1)
			got = m_File->Read(buffer, bytes);
		if (got == -1) {
			SetError(m_File->GetError());
			return -1;
		}
		// up to three bytes at the end that don't fill the mask stay as they are
		if (m_Mask != nullptr)
			for (auto i = m_Pos; i < std::min(m_Pos + got, m_Size / 4 * 4); i++)
				static_cast<char*>(buffer)[i - m_Pos] ^= m_Mask[i % 4];
		m_Pos += got;
		return got;
	}
	int WriteInternal(const void*, size_t) override { return -1; }

  private:
	std::unique_ptr<RageFileBasic> m_File;
	int m_Offset;
	int m_Size;
	int m_Pos = 0;
	const char* m_Mask;
};

/* The samples in an .ojm and the cover in its .ojn, as the files
 * _o2jam/0001.ogg and _o2jam/cover.jpg. They are read where they are, nothing
 * is written to the disk. */
class SampleBank
{
  public:
	SampleBank() = default;
	SampleBank(const std::string& ojn, const std::string& ojm)
	  : m_Ojm(ojm)
	{
		RageFile f;
		OJNHeader h;
		if (f.Open(ojn, RageFile::READ) &&
			ParseHeader(ReadAt(f, 0, HEADER_SIZE), h, f.GetFileSize()) &&
			HasCover(h, f.GetFileSize()))
			m_Files[COVER] = { ojn, h.noteOffset[3], h.coverSize };
		f.Close();

		std::vector<OJMSample> samples;
		if (ojm.empty() || !f.Open(ojm, RageFile::READ) ||
			!ListOJM(f, m_Scrambled, samples)) {
			Locator::getLogger()->warn("OJN: no sample bank I can read for {}",
									   ojn);
			return;
		}
		for (const auto& s : samples)
			if (s.wavHeader >= 0)
				m_Wavs.push_back(s);
		std::stable_sort(
		  samples.begin(), samples.end(), [](const auto& a, const auto& b) {
			  return a.id < b.id;
		  });
		for (const auto& s : samples) {
			const auto name = SampleFileName(s);
			m_Samples.push_back(name);
			const auto wav = s.wavHeader >= 0;
			m_Files[name] = { ojm,
							  static_cast<int>(s.offset),
							  static_cast<int>(s.size) + (wav ? WAV_HEADER : 0),
							  s.mask,
							  wav ? s.id : -1 };
		}
	}

	struct File
	{
		std::string from; // the .ojm or .ojn
		int offset;
		int size;
		const char* mask = nullptr;
		int wav = -1; // id, of a wav
	};
	// by lower-case name
	const std::map<std::string, File>& Files() const { return m_Files; }
	const File* Find(const std::string& name) const
	{
		const auto it = m_Files.find(make_lower(name));
		return it == m_Files.end() ? nullptr : &it->second;
	}
	// the samples' names, by id
	const std::vector<std::string>& Samples() const { return m_Samples; }

	RageFileBasic* Open(const std::string& name, int& err)
	{
		err = ENOENT;
		const auto* f = Find(name);
		if (f == nullptr)
			return nullptr;
		if (f->wav >= 0) {
			std::lock_guard<std::mutex> lk(m_WavMutex);
			if (m_WavData.empty())
				ReadWavs();
			const auto it = m_WavData.find(f->wav);
			if (it == m_WavData.end())
				return nullptr;
			auto* file = new RageFileObjMem;
			file->PutString(it->second);
			return file;
		}
		auto* from = FILEMAN->Open(f->from, RageFile::READ, err);
		return from == nullptr
				 ? nullptr
				 : new RageFileObjPart(from, f->offset, f->size, f->mask);
	}

  private:
	static constexpr const char* COVER = "_o2jam/cover.jpg";
	static constexpr int WAV_HEADER = 44; // what WavFile puts in front

	/* The wavs are scrambled with a key that runs on from one to the next, so
	 * they are all read at once, and kept as long as the bank is. */
	void ReadWavs()
	{
		RageFile f;
		if (!f.Open(m_Ojm, RageFile::READ))
			return;
		AccXor acc;
		for (const auto& s : m_Wavs) {
			auto pcm = ReadAt(f, s.offset, s.size);
			if (m_Scrambled) {
				Rearrange(pcm);
				acc.Apply(pcm);
			}
			m_WavData[s.id] = WavFile(ReadAt(f, s.wavHeader, 56), pcm);
		}
	}

	std::string m_Ojm;
	bool m_Scrambled = false;
	std::vector<std::string> m_Samples;
	std::map<std::string, File> m_Files;
	std::vector<OJMSample> m_Wavs; // in the bank's order
	std::mutex m_WavMutex;
	std::map<int, std::string> m_WavData;
};

/* The banks looked at last. */
class BankCache
{
  public:
	using Bank = std::shared_ptr<SampleBank>;

	// read is only called when the bank isn't here. Threads that want the same
	// one wait for the first.
	template<typename Read>
	Bank Get(const std::string& key, Read read)
	{
		std::promise<Bank> done;
		{
			std::unique_lock<std::mutex> lk(m_Mutex);
			for (auto it = m_Banks.begin(); it != m_Banks.end(); ++it)
				if (it->first == key) {
					m_Banks.splice(m_Banks.begin(), m_Banks, it);
					const auto bank = it->second;
					lk.unlock();
					return bank.get();
				}
			m_Banks.emplace_front(key, done.get_future().share());
			Trim();
		}
		// others may be waiting for this one: they get an answer either way
		Bank bank;
		try {
			bank = read();
		} catch (const std::exception& e) {
			Locator::getLogger()->warn("OJN: can't read {}: {}", key, e.what());
			bank = std::make_shared<SampleBank>();
		}
		done.set_value(bank);
		return bank;
	}
	// the files can have changed since: read them again next time
	void Drop(const std::string& key)
	{
		std::lock_guard<std::mutex> lk(m_Mutex);
		m_Banks.remove_if([&](const auto& b) { return b.first == key; });
	}
	void Clear()
	{
		std::lock_guard<std::mutex> lk(m_Mutex);
		m_Banks.clear();
	}
	void SetKept(size_t banks)
	{
		std::lock_guard<std::mutex> lk(m_Mutex);
		m_Kept = std::max(banks, BANKS_KEPT);
		Trim();
	}

  private:
	static constexpr size_t BANKS_KEPT = 4;

	void Trim()
	{
		while (m_Banks.size() > m_Kept)
			m_Banks.pop_back();
	}

	std::mutex m_Mutex;
	std::list<std::pair<std::string, std::shared_future<Bank>>> m_Banks;
	size_t m_Kept = BANKS_KEPT;
};

BankCache g_Banks;

/* ---- song folders ---- */

// the chart of a song folder, or nothing
std::string
ChartIn(const std::string& dir)
{
	std::vector<std::string> files;
	OJNLoader::GetApplicableFiles(dir, files);
	return files.empty() ? ""
						 : dir + *std::min_element(files.begin(), files.end());
}

// the bank of a song folder
BankCache::Bank
BankIn(const std::string& dir)
{
	return g_Banks.Get(make_lower(dir), [&dir] {
		const auto ojn = ChartIn(dir);
		if (ojn.empty())
			return std::make_shared<SampleBank>();
		RageFile f;
		OJNHeader h;
		if (f.Open(ojn, RageFile::READ))
			ParseHeader(ReadAt(f, 0, HEADER_SIZE), h);
		f.Close();
		auto ojm = dir + h.ojmFile;
		if (h.ojmFile.empty() || !IsAFile(ojm)) {
			// the header name may differ in case or be missing
			std::vector<std::string> found;
			FILEMAN->GetDirListing(dir + "*.ojm", found, ONLY_FILE, false);
			ojm = found.empty() ? "" : dir + found[0];
		}
		return std::make_shared<SampleBank>(ojn, ojm);
	});
}

/* Gives every song folder with an .ojn in it the files of its bank, under
 * _o2jam/. It comes before the disk: older builds wrote these files there, and
 * those are only used when the .ojm is gone. */
class SampleDriver : public RageFileDriver
{
  public:
	SampleDriver()
	  : RageFileDriver(new NullFilenameDB)
	{
	}

	RageFileBasic* Open(const std::string& sPath, int iMode, int& iErr) override
	{
		if ((iMode & RageFile::WRITE) != 0) {
			iErr = ERROR_WRITING_NOT_SUPPORTED;
			return nullptr;
		}
		std::string dir;
		iErr = ENOENT;
		return SplitPath(sPath, dir)
				 ? BankIn(dir)->Open(sPath.substr(dir.size()), iErr)
				 : nullptr;
	}
	void GetDirListing(const std::string& /* sPath */,
					   std::vector<std::string>& /* asAddTo */,
					   DirListingReturnFilter /* returnFilter */,
					   bool /* bReturnPathToo */) override
	{
	}
	RageFileManager::FileType GetFileType(const std::string& sPath) override
	{
		return GetFileSizeInBytes(sPath) == -1 ? RageFileManager::TYPE_NONE
											   : RageFileManager::TYPE_FILE;
	}
	int GetFileSizeInBytes(const std::string& sPath) override
	{
		std::string dir;
		if (!SplitPath(sPath, dir))
			return -1;
		const auto bank = BankIn(dir);
		const auto* f = bank->Find(sPath.substr(dir.size()));
		return f == nullptr ? -1 : f->size;
	}
	int GetFileHash(const std::string& sPath) override
	{
		std::string dir;
		if (!SplitPath(sPath, dir))
			return -1;
		const auto bank = BankIn(dir);
		const auto* f = bank->Find(sPath.substr(dir.size()));
		return f == nullptr ? -1 : FILEMAN->GetFileHash(f->from);
	}
	int GetPathValue(const std::string& /* sPath */) override { return -1; }
	void FlushDirCache(const std::string& /* sPath */) override
	{
		g_Banks.Clear();
	}

  private:
	// "/Songs/pack/song/_o2jam/0001.ogg" -> "/Songs/pack/song/". Every file the
	// game opens comes by here, so anything else has to be told apart quickly.
	static bool SplitPath(const std::string& path, std::string& dir)
	{
		const auto slash = path.rfind('/');
		if (slash == std::string::npos || slash < SAMPLE_DIR.size())
			return false;
		const auto at = slash + 1 - SAMPLE_DIR.size();
		if (path[at - 1] != '/' ||
			!EqualsNoCase(path.substr(at, SAMPLE_DIR.size()), SAMPLE_DIR))
			return false;
		dir = path.substr(0, at);
		return true;
	}
};

// sample id -> index in the song's keysound list, from the file names
std::map<int, int>
KeysoundIndices(const Song& song)
{
	std::map<int, int> ids;
	for (size_t i = 0; i < song.m_vsKeysoundFile.size(); i++) {
		const auto& f = song.m_vsKeysoundFile[i];
		if (f.compare(0, SAMPLE_DIR.size(), SAMPLE_DIR) != 0)
			continue;
		ids[atoi(f.c_str() + SAMPLE_DIR.size())] = static_cast<int>(i);
	}
	return ids;
}

/* ---- notes ---- */

int
DiffIndex(Difficulty dc)
{
	switch (dc) {
		case Difficulty_Easy:
			return 0;
		case Difficulty_Medium:
			return 1;
		default:
			return 2;
	}
}

bool
ReadChart(const std::string& block, float headerBpm, Steps& out)
{
	const auto& keysounds = KeysoundIndices(*out.m_pSong);
	auto keysound = [&](int value, int type) {
		auto id = value - 1;
		if (type % 8 > 3)
			id += 1000;
		const auto it = keysounds.find(id);
		return it == keysounds.end() ? -1 : it->second;
	};

	struct Package
	{
		int measure;
		int channel;
		size_t off;
		int count;
	};
	std::vector<Package> packages;
	std::map<int, float> measureLength; // in measures, default 1
	int lastMeasure = 0;
	for (size_t off = 0; off + 8 <= block.size();) {
		Package p{ Get<int32_t>(block, off),
				   Get<int16_t>(block, off + 4),
				   off + 8,
				   Get<int16_t>(block, off + 6) };
		off += 8 + 4 * static_cast<size_t>(std::max(p.count, 0));
		if (p.measure < 0 || p.measure > 10000 || p.count <= 0 ||
			off > block.size())
			continue;
		lastMeasure = std::max(lastMeasure, p.measure);
		if (p.channel == 0) {
			for (int i = 0; i < p.count; i++) {
				const auto v = Get<float>(block, p.off + 4 * i);
				if (v > 0.f && std::isfinite(v))
					measureLength[p.measure] = v;
			}
		}
		packages.push_back(p);
	}
	if (packages.empty())
		return false;

	// beat where each measure starts
	std::vector<double> measureBeat(lastMeasure + 2, 0.0);
	for (int m = 0; m <= lastMeasure; m++) {
		const auto it = measureLength.find(m);
		const double len = it == measureLength.end() ? 1.0 : it->second;
		measureBeat[m + 1] = measureBeat[m] + 4.0 * len;
	}
	if (measureBeat.back() * ROWS_PER_BEAT >= MAX_NOTE_ROW) {
		Locator::getLogger()->warn("OJN: {} has measures too long to play",
								   out.GetFilename());
		return false;
	}
	auto rowAt = [&](const Package& p, int i) {
		const auto len = measureBeat[p.measure + 1] - measureBeat[p.measure];
		return BeatToNoteRow(
		  static_cast<float>(measureBeat[p.measure] + len * i / p.count));
	};

	TimingData td;
	td.m_fBeat0OffsetInSeconds = 0.f;
	td.SetBPMAtRow(0,
				   headerBpm > 0.f && headerBpm < WARP_BPM ? headerBpm : 120.f);
	for (const auto& [m, len] : measureLength) {
		if (std::abs(len - 1.f) < 0.0001f)
			continue;
		// measure length as n/den with the smallest den that fits
		for (int den = 4; den <= 192; den++) {
			const auto num = len * den;
			if (std::abs(num - std::round(num)) < 0.001f && num >= 1.f) {
				td.SetTimeSignatureAtRow(BeatToNoteRow(static_cast<float>(
										   measureBeat[m])),
										 static_cast<int>(std::round(num)),
										 den);
				td.SetTimeSignatureAtRow(
				  BeatToNoteRow(static_cast<float>(measureBeat[m + 1])), 4, 4);
				break;
			}
		}
	}

	const auto tracks = GAMEMAN->GetStepsTypeInfo(out.m_StepsType).iNumTracks;
	NoteData nd;
	nd.SetNumTracks(tracks);
	std::vector<int> holdStart(tracks, -1);
	struct Auto
	{
		int row;
		int index;
	};
	std::vector<Auto> autos;

	// events in time order, so long note ends follow their heads
	struct Event
	{
		int row;
		int channel;
		int value;
		int type;
	};
	std::vector<Event> events;
	std::vector<std::pair<int, float>> bpms{ { 0, td.GetBPMAtRow(0) } };
	for (const auto& p : packages) {
		for (int i = 0; i < p.count; i++) {
			const auto at = p.off + 4 * i;
			const auto row = rowAt(p, i);
			if (p.channel == 1) {
				const auto bpm = Get<float>(block, at);
				if (bpm > 0.f)
					bpms.emplace_back(row, bpm);
				continue;
			}
			if (p.channel == 0)
				continue;
			const auto value = Get<int16_t>(block, at);
			if (value == 0)
				continue;
			events.push_back(
			  { row, p.channel, value, Get<uint8_t>(block, at + 3) });
		}
	}
	/* Charters skip a stretch of a chart (often the first beat) with an
	 * absurd bpm such as 2^32, which makes it take no time. Taken as a bpm,
	 * the lead-in before beat 0 runs at it and the song position goes to
	 * hundreds of millions of beats below zero, which the engine treats as
	 * fatal. Such a stretch is a warp: it lasts until the next sane bpm,
	 * and the bpm before it carries on. O2Jam hits a note in the stretch
	 * at the instant it takes, but the engine can't judge a note in a warp
	 * (Angelus): such notes move to the warp's end, which is the same time.
	 */
	std::vector<std::pair<int, int>> warps; // [start, end) rows
	{
		std::stable_sort(bpms.begin(), bpms.end(), [](auto& a, auto& b) {
			return a.first < b.first;
		});
		int warpStart = -1;
		for (const auto& [row, bpm] : bpms) {
			if (bpm >= WARP_BPM) {
				if (warpStart == -1)
					warpStart = row;
				continue;
			}
			if (warpStart != -1 && row > warpStart)
				warps.emplace_back(warpStart, row);
			warpStart = -1;
			td.SetBPMAtRow(row, bpm);
		}
		if (warpStart != -1) {
			const auto end = BeatToNoteRow(
			  static_cast<float>(measureBeat[lastMeasure + 1]));
			if (end > warpStart)
				warps.emplace_back(warpStart, end);
		}
		for (const auto& [start, end] : warps)
			td.AddSegment(WarpSegment(start, NoteRowToBeat(end - start)));
	}
	for (auto& e : events)
		for (const auto& [start, end] : warps)
			if (start <= e.row && e.row < end)
				e.row = end;

	std::stable_sort(events.begin(), events.end(), [](auto& a, auto& b) {
		return a.row < b.row;
	});

	for (const auto& e : events) {
		const auto index = keysound(e.value, e.type);
		if (e.channel > 8) {
			autos.push_back({ e.row, index });
			continue;
		}
		const auto track = e.channel - 2;
		if (track < 0 || track >= tracks)
			continue;
		const auto type = e.type % 4;
		if (type == 3) { // long note end
			if (holdStart[track] != -1 && holdStart[track] < e.row) {
				TapNote tn = nd.GetTapNote(track, holdStart[track]);
				tn.type = TapNoteType_HoldHead;
				tn.subType = TapNoteSubType_Hold;
				nd.AddHoldNote(track, holdStart[track], e.row, tn);
			}
			holdStart[track] = -1;
			continue;
		}
		TapNote tn = TAP_ORIGINAL_TAP;
		tn.iKeysoundIndex = index;
		nd.SetTapNote(track, e.row, tn);
		holdStart[track] = type == 2 ? e.row : -1;
	}

	/* Most O2Jam charts made outside the original game keep the whole song
	 * in one sample started once by the background channel. Play that as
	 * the song's music instead of as a keysound: it then goes through the
	 * same path as every other chart, with the global offset applied the
	 * same way, and the beat-0 offset puts the chart where the sample starts.
	 */
	int musicIndex = -1;
	for (size_t i = 0; i < out.m_pSong->m_vsKeysoundFile.size(); i++)
		if (out.m_pSong->m_vsKeysoundFile[i] == out.m_pSong->m_sMusicFile)
			musicIndex = static_cast<int>(i);
	/* A song without a backing track, made only of keysounds: its longest
	 * sample is one more keysound (MANIERA-Density: half a second, played a
	 * minute into the song). Taken for the music, it put the chart's 0 there. */
	if (musicIndex >= 0 &&
		!OJNLoader::IsBackingTrack(out.m_pSong->GetSongDir(),
								   out.m_pSong->m_vsKeysoundFile[musicIndex]))
		musicIndex = -1;
	auto musicStarts = std::count_if(
	  autos.begin(), autos.end(), [&](auto& a) { return a.index == musicIndex; });
	/* Some banks hold the backing track twice under two ids, and the chart
	 * starts the copy that isn't the music file (Frantic Arcade: 1000 and
	 * 1001). Left as a keysound, it played on top of the music file, which
	 * AutoKeysounds starts at 0: the song came out doubled, a moment apart.
	 * A sample with the music file's exact bytes counts as the music. */
	if (musicIndex >= 0 && musicStarts == 0) {
		const auto& dir = out.m_pSong->GetSongDir();
		const auto& files = out.m_pSong->m_vsKeysoundFile;
		const auto size = GetFileSizeInBytes(dir + files[musicIndex]);
		std::string music;
		for (size_t i = 0; i < files.size() && size > 0; i++) {
			const auto idx = static_cast<int>(i);
			if (idx == musicIndex ||
				GetFileSizeInBytes(dir + files[i]) != size ||
				std::count_if(autos.begin(), autos.end(), [&](auto& a) {
					return a.index == idx;
				}) != 1)
				continue;
			std::string other;
			if (music.empty() && !ReadWholeFile(dir + files[musicIndex], music))
				break;
			if (ReadWholeFile(dir + files[i], other) && other == music) {
				musicIndex = idx;
				musicStarts = 1;
				break;
			}
		}
	}
	/* One bank can hold a different backing track for each difficulty
	 * (Lachryma <Re:Queen'M>: EX and HX start 1000, NX starts 1001, a
	 * different take at another BPM). The song's music file is the longest
	 * sample, so a chart that starts another one played both at once, in
	 * gameplay and in the song select preview. Such a chart gets its own
	 * music file: its biggest background sample started once, when that is
	 * a backing track and not just a long keysound. */
	if (musicIndex >= 0 && musicStarts == 0) {
		const auto& dir = out.m_pSong->GetSongDir();
		const auto& files = out.m_pSong->m_vsKeysoundFile;
		const auto musicSize = GetFileSizeInBytes(dir + files[musicIndex]);
		int best = -1;
		int bestSize = 0;
		for (const auto& a : autos) {
			if (a.index < 0 || a.index >= static_cast<int>(files.size()) ||
				std::count_if(autos.begin(), autos.end(), [&](auto& b) {
					return b.index == a.index;
				}) != 1)
				continue;
			const auto size = GetFileSizeInBytes(dir + files[a.index]);
			if (size > bestSize) {
				best = a.index;
				bestSize = size;
			}
		}
		if (best >= 0 && bestSize >= BACKING_TRACK_MIN_BYTES &&
			bestSize >= musicSize / 4) {
			out.SetMusicFile(files[best]);
			musicIndex = best;
			musicStarts = 1;
		}
	}
	if (musicIndex >= 0 && musicStarts == 1) {
		const auto it = std::find_if(autos.begin(), autos.end(), [&](auto& a) {
			return a.index == musicIndex;
		});
		std::stable_sort(bpms.begin(), bpms.end(), [](auto& a, auto& b) {
			return a.first < b.first;
		});
		double seconds = 0.0;
		int lastRow = 0;
		float bpm = bpms.front().second;
		for (const auto& [row, b] : bpms) {
			if (row >= it->row)
				break;
			seconds += NoteRowToBeat(row - lastRow) * 60.0 / bpm;
			lastRow = row;
			bpm = b;
		}
		seconds += NoteRowToBeat(it->row - lastRow) * 60.0 / bpm;
		td.m_fBeat0OffsetInSeconds = static_cast<float>(seconds);
		autos.erase(it);
	}

	// background samples go on a free lane as autoplay keysounds
	for (const auto& a : autos) {
		if (a.index < 0)
			continue;
		for (int d : { 0, -1, 1 }) {
			const auto row = a.row + d;
			if (row < 0)
				continue;
			auto placed = false;
			for (int t = 0; t < tracks && !placed; t++) {
				if (nd.GetTapNote(t, row) == TAP_EMPTY &&
					!nd.IsHoldNoteAtRow(t, row)) {
					TapNote tn = TAP_ORIGINAL_AUTO_KEYSOUND;
					tn.iKeysoundIndex = a.index;
					nd.SetTapNote(t, row, tn);
					placed = true;
				}
			}
			if (placed)
				break;
		}
	}

	td.TidyUpData(false);
	out.SetNoteData(nd);
	out.m_Timing = td;
	out.TidyUpData();
	out.SetSavedToDisk(true);
	return true;
}

/* O2Jam keeps every .ojn/.ojm loose in one folder (its Music folder). Such
 * charts are read where they lie, and nothing is written next to them: each
 * one is a song folder that exists only in memory, /@o2jam/<pack>/<chart>/,
 * served by the driver below. It holds the .ojn (read from the pack folder),
 * and _o2jam/ with the samples and cover, read out of the .ojm and .ojn. */
const std::string VIRTUAL_ROOT = "/@o2jam/";
// older builds gave loose charts real folders under <pack>/_o2jam/
const std::string LOOSE_HOLDER = "_o2jam";
const std::string LOOSE_NOTE = "o2jam-chart.txt";

std::string
WithSlash(std::string d)
{
	if (!d.empty() && d.back() != '/')
		d += '/';
	return d;
}

// "a/b/c/" -> "a/b/", "c"
void
SplitLast(const std::string& dir, std::string& parent, std::string& last)
{
	auto d = dir;
	while (!d.empty() && d.back() == '/')
		d.pop_back();
	const auto at = d.rfind('/');
	parent = at == std::string::npos ? "" : d.substr(0, at + 1);
	last = at == std::string::npos ? d : d.substr(at + 1);
}

// removes a chart folder an older build made under <pack>/_o2jam/
void
RemoveLooseHolder(const std::string& dir)
{
	std::vector<std::string> files;
	FILEMAN->GetDirListing(dir + SAMPLE_DIR + "*", files, ONLY_FILE, true);
	for (const auto& f : files)
		FILEMAN->Remove(f);
	FILEMAN->Remove(dir + LOOSE_HOLDER); // its samples folder
	files.clear();
	FILEMAN->GetDirListing(dir + "*", files, ONLY_FILE, true);
	for (const auto& f : files)
		FILEMAN->Remove(f);
	auto self = dir;
	while (!self.empty() && self.back() == '/')
		self.pop_back();
	FILEMAN->Remove(self);
}

struct LooseChart
{
	std::string vdir;  // "/<pack>/<stem>/", inside the driver
	std::string pack;  // the real pack folder, with a slash
	std::string chart; // .ojn file name
	std::string bank;  // .ojm file name, or empty
	bool populated = false;
};

class LooseChartDriver : public RageFileDriver
{
  public:
	LooseChartDriver()
	  : RageFileDriver(new NullFilenameDB)
	{
	}

	void Register(const LooseChart& c, int ojnSize, int hash)
	{
		std::lock_guard<std::mutex> lk(m_Mutex);
		const auto key = make_lower(c.vdir);
		auto it = m_Charts.find(key);
		if (it != m_Charts.end() && it->second.chart != c.chart)
			FDB->DelFile(it->second.vdir + it->second.chart);
		auto& slot = m_Charts[key];
		const auto keepFiles = it != m_Charts.end() &&
							   slot.chart == c.chart && slot.bank == c.bank &&
							   m_Hashes[key] == hash;
		const auto populated = keepFiles && slot.populated;
		slot = c;
		slot.populated = populated;
		m_Hashes[key] = hash;
		FDB->AddFile(c.vdir + c.chart, ojnSize, hash);
		FDB->AddFile(c.vdir + SAMPLE_DIR, 0, 0);
	}

	// forgets the pack's charts that aren't in live (keys of Register)
	void Forget(const std::string& packName, const std::set<std::string>& live)
	{
		std::lock_guard<std::mutex> lk(m_Mutex);
		const auto prefix = make_lower("/" + packName + "/");
		for (auto it = m_Charts.begin(); it != m_Charts.end();) {
			if (it->first.compare(0, prefix.size(), prefix) == 0 &&
				live.count(it->first) == 0u) {
				FDB->DelFile(it->second.vdir + it->second.chart);
				m_Hashes.erase(it->first);
				it = m_Charts.erase(it);
			} else
				++it;
		}
	}

	// the samples of the chart in song folder sDir (/@o2jam/...), by id
	std::vector<std::string> Samples(const std::string& sDir)
	{
		std::unique_lock<std::mutex> lk(m_Mutex);
		const auto bank = Load(
		  make_lower(WithSlash(sDir.substr(VIRTUAL_ROOT.size() - 1))), lk);
		return bank ? bank->Samples() : std::vector<std::string>();
	}

	RageFileBasic* Open(const std::string& sPath, int iMode, int& iErr) override
	{
		if ((iMode & RageFile::WRITE) != 0) {
			iErr = ERROR_WRITING_NOT_SUPPORTED;
			return nullptr;
		}
		iErr = ENOENT;
		std::string key, rest;
		if (!KeyOf(sPath, key, rest))
			return nullptr;
		std::unique_lock<std::mutex> lk(m_Mutex);
		auto it = m_Charts.find(key);
		if (it == m_Charts.end())
			return nullptr;
		if (make_lower(rest) == make_lower(it->second.chart)) {
			const auto real = it->second.pack + it->second.chart;
			lk.unlock();
			return FILEMAN->Open(real, iMode, iErr);
		}
		const auto bank = Load(key, lk);
		lk.unlock();
		return bank ? bank->Open(rest, iErr) : nullptr;
	}

	void GetDirListing(const std::string& sPath,
					   std::vector<std::string>& asAddTo,
					   DirListingReturnFilter returnFilter,
					   bool bReturnPathToo) override
	{
		Ensure(sPath);
		RageFileDriver::GetDirListing(
		  sPath, asAddTo, returnFilter, bReturnPathToo);
	}
	RageFileManager::FileType GetFileType(const std::string& sPath) override
	{
		Ensure(sPath);
		return RageFileDriver::GetFileType(sPath);
	}
	int GetFileSizeInBytes(const std::string& sPath) override
	{
		Ensure(sPath);
		return RageFileDriver::GetFileSizeInBytes(sPath);
	}
	int GetFileHash(const std::string& sPath) override
	{
		Ensure(sPath);
		return RageFileDriver::GetFileHash(sPath);
	}
	void FlushDirCache(const std::string& /* sPath */) override {}

  private:
	std::mutex m_Mutex;
	std::map<std::string, LooseChart> m_Charts; // lower-case vdir ->
	std::map<std::string, int> m_Hashes;

	// "/pack/stem/rest" -> "/pack/stem/" (lower case), "rest"
	static bool KeyOf(const std::string& path,
					  std::string& key,
					  std::string& rest)
	{
		size_t at = path.empty() || path[0] != '/' ? 0 : 1;
		const auto a = path.find('/', at);
		if (a == std::string::npos)
			return false;
		const auto b = path.find('/', a + 1);
		if (b == std::string::npos)
			return false;
		key = make_lower("/" + path.substr(at, b + 1 - at));
		rest = path.substr(b + 1);
		return true;
	}

	// the samples and cover only exist once something looks inside _o2jam/
	void Ensure(const std::string& sPath)
	{
		std::string key, rest;
		if (!KeyOf(sPath, key, rest) ||
			make_lower(rest).compare(0, SAMPLE_DIR.size(), SAMPLE_DIR) != 0)
			return;
		std::unique_lock<std::mutex> lk(m_Mutex);
		auto it = m_Charts.find(key);
		if (it != m_Charts.end() && !it->second.populated)
			Load(key, lk);
	}

	/* Called with m_Mutex held through lk, and holds it again on return. It is
	 * let go while the bank is read, so that threads loading different charts
	 * don't wait for each other. */
	BankCache::Bank Load(const std::string& key, std::unique_lock<std::mutex>& lk)
	{
		auto c = m_Charts.find(key);
		if (c == m_Charts.end())
			return nullptr;
		const auto chart = c->second;
		const auto hash = m_Hashes[key];

		lk.unlock();
		const auto bank =
		  g_Banks.Get(VIRTUAL_ROOT + key + std::to_string(hash), [&chart] {
			  return std::make_shared<SampleBank>(
				chart.pack + chart.chart,
				chart.bank.empty() ? "" : chart.pack + chart.bank);
		  });
		lk.lock();

		// the chart can be gone or changed by now
		c = m_Charts.find(key);
		if (c != m_Charts.end() && !c->second.populated &&
			c->second.chart == chart.chart && c->second.bank == chart.bank &&
			m_Hashes[key] == hash) {
			for (const auto& [name, f] : bank->Files())
				FDB->AddFile(chart.vdir + name, f.size, f.size);
			c->second.populated = true;
		}
		return bank;
	}
};

LooseChartDriver* g_LooseDriver = nullptr;
std::mutex g_LooseDriverMutex;

LooseChartDriver*
LooseDriver()
{
	std::lock_guard<std::mutex> lk(g_LooseDriverMutex);
	if (g_LooseDriver == nullptr) {
		g_LooseDriver = new LooseChartDriver;
		FILEMAN->Mount(g_LooseDriver, VIRTUAL_ROOT);
	}
	return g_LooseDriver;
}

bool
IsLooseSongDir(const std::string& sDir)
{
	return sDir.size() > VIRTUAL_ROOT.size() &&
		   make_lower(sDir.substr(0, VIRTUAL_ROOT.size())) == VIRTUAL_ROOT;
}

} // namespace

void
OJNLoader::GetApplicableFiles(const std::string& sPath,
							  std::vector<std::string>& out)
{
	FILEMAN->GetDirListing(sPath + std::string("*.ojn"), out, ONLY_FILE);
}

bool
OJNLoader::IsBackingTrack(const std::string& songDir, const std::string& sample)
{
	return GetFileSizeInBytes(songDir + sample) >=
		   (make_lower(GetExtension(sample)) == "wav"
			  ? BACKING_TRACK_MIN_BYTES_WAV
			  : BACKING_TRACK_MIN_BYTES);
}

bool
OJNLoader::IsJustKeysound(const std::string& songDir,
						  const std::string& musicFile)
{
	return musicFile.compare(0, SAMPLE_DIR.size(), SAMPLE_DIR) == 0 &&
		   !IsBackingTrack(songDir, musicFile);
}

bool
OJNLoader::IsShiftedByKeysound(const Song& song)
{
	// (only songs with notes before 0, which a chart in O2Jam can't have, or
	// moved so far that the first note is at 0: the others needn't be opened)
	const auto first = song.GetFirstSecond();
	const auto moved =
	  first < 0.F ||
	  (first == 0.F && song.m_SongTiming.m_fBeat0OffsetInSeconds != 0.F);
	return moved && IsJustKeysound(song.GetSongDir(), song.m_sMusicFile);
}

bool
OJNLoader::IsLooseChartHolder(const std::string& dir)
{
	std::string parent, last;
	SplitLast(dir, parent, last);
	return last == LOOSE_HOLDER;
}

bool
OJNLoader::LoadNoteDataFromSimfile(const std::string& path, Steps& out)
{
	std::string d;
	OJNHeader h;
	if (!ReadWholeFile(path, d) || !ParseHeader(d, h))
		return false;
	return ReadChart(
	  ChartBlock(d, h, DiffIndex(out.GetDifficulty())), h.bpm, out);
}

bool
OJNLoader::LoadFromDir(const std::string& sDir, Song& out)
{
	const auto path = ChartIn(sDir);
	if (path.empty())
		return false;

	std::string d;
	OJNHeader h;
	if (!ReadWholeFile(path, d) || !ParseHeader(d, h)) {
		Locator::getLogger()->warn("OJN: {} isn't an O2Jam chart", path);
		return false;
	}

	if (IsLooseSongDir(sDir))
		out.m_vsKeysoundFile = LooseDriver()->Samples(sDir);
	else {
		g_Banks.Drop(make_lower(sDir));
		out.m_vsKeysoundFile = BankIn(sDir)->Samples();
	}

	// cover image, plus the small thumbnail after it
	if (HasCover(h, d.size())) {
		const auto cover = SAMPLE_DIR + "cover.jpg";
		out.m_sBackgroundFile = cover;
		out.m_sJacketFile = cover;
		out.m_sBannerFile = cover;
	}

	std::string title = h.title;
	std::string artist = h.artist;
	std::string noter = h.noter;
	KoreanToUtf8(title);
	KoreanToUtf8(artist);
	KoreanToUtf8(noter);

	out.m_sSongFileName = path;
	NotesLoader::GetMainAndSubTitlesFromFullTitle(
	  title, out.m_sMainTitle, out.m_sSubTitle);
	out.m_sArtist = artist;
	out.m_sGenre = GENRES[(h.genre < 0 || h.genre > 10) ? 10 : h.genre];
	out.m_sCredit = noter;

	/* The longest sample is the backing track when there is one. ReadChart
	 * turns it into real music when the chart starts it once; otherwise it
	 * only serves the preview and song length, and AutoKeysounds won't play
	 * it on top of the keysounds. */
	{
		size_t best = 0;
		for (const auto& f : out.m_vsKeysoundFile) {
			const auto size =
			  static_cast<size_t>(std::max(GetFileSizeInBytes(sDir + f), 0));
			if (size > best) {
				best = size;
				out.m_sMusicFile = f;
			}
		}
	}

	// EX/NX/HX; the same chart is often stored more than once, keep one
	const Difficulty diffs[3] = { Difficulty_Easy,
								  Difficulty_Medium,
								  Difficulty_Hard };
	std::set<std::string> seen;
	Steps* main = nullptr;
	for (int i = 2; i >= 0; i--) {
		const auto block = ChartBlock(d, h, i);
		if (block.empty() || !seen.insert(block).second)
			continue;
		auto* steps = out.CreateSteps();
		steps->SetFilename(path);
		steps->m_StepsType = StepsType_kb7_single;
		steps->m_StepsTypeStr =
		  GAMEMAN->GetStepsTypeInfo(StepsType_kb7_single).szName;
		steps->SetDifficulty(diffs[i]);
		steps->SetMeter(h.level[i]);
		steps->SetCredit(noter);
		if (!ReadChart(block, h.bpm, *steps)) {
			delete steps;
			continue;
		}
		out.AddSteps(steps);
		if (main == nullptr)
			main = steps;
	}
	if (main == nullptr)
		return false;
	out.m_SongTiming = main->m_Timing;
	return true;
}

std::vector<std::string>
OJNLoader::LooseChartSongs(const std::string& packDirIn)
{
	std::vector<std::string> songs;
	const auto dir = WithSlash(packDirIn);
	if (dir.empty())
		return songs;
	std::string parent, packName;
	SplitLast(dir, parent, packName);

	// folders an older build made for loose charts: nothing needs them now
	const auto holderDir = dir + LOOSE_HOLDER + "/";
	if (FILEMAN->IsADirectory(dir + LOOSE_HOLDER)) {
		std::vector<std::string> holders;
		FILEMAN->GetDirListing(holderDir + "*", holders, ONLY_DIR, false);
		for (const auto& name : holders)
			if (IsAFile(holderDir + name + "/" + LOOSE_NOTE))
				RemoveLooseHolder(holderDir + name + "/");
		FILEMAN->FlushDirCache(holderDir);
		std::vector<std::string> left;
		FILEMAN->GetDirListing(holderDir + "*", left, ANY_TYPE, false);
		if (left.empty())
			FILEMAN->Remove(dir + LOOSE_HOLDER);
		FILEMAN->FlushDirCache(dir);
	}

	std::vector<std::string> charts;
	FILEMAN->GetDirListing(dir + "*.ojn", charts, ONLY_FILE, false);
	std::set<std::string> live;
	if (charts.empty()) {
		if (g_LooseDriver != nullptr)
			g_LooseDriver->Forget(packName, live);
		return songs;
	}

	std::vector<std::string> banks;
	FILEMAN->GetDirListing(dir + "*.ojm", banks, ONLY_FILE, false);
	// by lower-case name: a Music folder can hold thousands of them
	std::map<std::string, std::string> bankByName;
	for (const auto& b : banks)
		bankByName.emplace(make_lower(b), b);
	auto findBank = [&](const std::string& name) -> std::string {
		const auto it = bankByName.find(make_lower(name));
		return it == bankByName.end() ? "" : it->second;
	};

	auto* driver = LooseDriver();
	std::sort(charts.begin(), charts.end());
	for (const auto& chart : charts) {
		const auto stem = GetFileNameWithoutExtension(chart);
		// a copy in a song folder of its own wins
		if (IsAFile(dir + stem + "/" + chart))
			continue;
		RageFile f;
		OJNHeader h;
		std::string bank;
		if (f.Open(dir + chart, RageFile::READ) &&
			ParseHeader(ReadAt(f, 0, HEADER_SIZE), h))
			bank = findBank(h.ojmFile);
		f.Close();
		if (bank.empty())
			bank = findBank(SetExtension(chart, "ojm"));

		LooseChart c;
		c.vdir = "/" + packName + "/" + stem + "/";
		c.pack = dir;
		c.chart = chart;
		c.bank = bank;
		const auto hash = static_cast<int>(
		  GetHashForFile(dir + chart) * 31u +
		  (bank.empty() ? 0u : GetHashForFile(dir + bank)));
		driver->Register(c, GetFileSizeInBytes(dir + chart), hash);
		if (live.insert(make_lower(c.vdir)).second)
			songs.push_back(VIRTUAL_ROOT + packName + "/" + stem);
	}
	driver->Forget(packName, live);
	Locator::getLogger()->info(
	  "OJN: {} loose O2Jam charts in {}", songs.size(), dir);
	return songs;
}

void
OJNLoader::ServeSamples()
{
	static std::once_flag once;
	std::call_once(once, [] { FILEMAN->Mount(new SampleDriver, "/", false); });
}

void
OJNLoader::SetBanksKept(int banks)
{
	g_Banks.SetKept(static_cast<size_t>(std::max(banks, 0)));
}

bool
OJNLoader::IsO2JamSteps(const Steps* steps)
{
	if (steps == nullptr)
		return false;
	const auto& fn = steps->GetFilename();
	if (fn.size() < 4)
		return false;
	auto ext = fn.substr(fn.size() - 4);
	std::transform(ext.begin(), ext.end(), ext.begin(), [](unsigned char c) {
		return static_cast<char>(std::tolower(c));
	});
	return ext == ".ojn";
}

bool
OJNLoader::PlaysByO2Jam(const Steps* steps, int playMode)
{
	if (steps == nullptr || steps->m_StepsType != StepsType_kb7_single)
		return false;
	switch (playMode) {
		case BMSPlayMode_O2Jam:
			return true;
		case BMSPlayMode_BMS:
			return false;
		default:
			return IsO2JamSteps(steps);
	}
}

bool
OJNLoader::IsO2JamPlay()
{
	const Steps* steps = GAMESTATE->m_pCurSteps;
	if (steps == nullptr || GAMESTATE->m_pPlayerState == nullptr)
		return IsO2JamSteps(steps);
	return PlaysByO2Jam(
	  steps,
	  GAMESTATE->m_pPlayerState->m_PlayerOptions.GetCurrent().m_BMSPlayMode);
}

bool
OJNLoader::IsO2JamScore(const HighScore& hs, const Steps* steps)
{
	auto mods = hs.GetModifiers();
	std::transform(mods.begin(), mods.end(), mods.begin(), [](unsigned char c) {
		return static_cast<char>(std::tolower(c));
	});
	if (mods.find("o2jamhard") != std::string::npos)
		return true;
	if (mods.find("bmsmode") != std::string::npos)
		return false;
	return IsO2JamSteps(steps);
}
