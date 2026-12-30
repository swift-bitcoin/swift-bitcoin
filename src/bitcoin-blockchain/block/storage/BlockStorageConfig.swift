// Persistent storage depends on swift-nio and swift-lmdb, which the Server trait gates: it is unavailable
// on platforms such as WebAssembly/WASI, where the chain runs in-memory only.
#if Server
    import _NIOFileSystem

    struct BlockStorageConfig {
        // TODO-074: Let blockchain service choose default max file size
        init(
            path: FilePath? = nil,
            magic: UInt32 = 0, // Default 0 for transient storage
            maxBlock: Int = 0,
            maxFileSize: Int = 0x8000000 // 128 MiB = 134,217,728 bytes
        ) {
            self.path = path
            self.magic = magic
            self.maxBlock = maxBlock
            self.maxFileSize = maxFileSize
        }

        let path: FilePath?
        let magic: UInt32
        let maxBlock: Int

        // In bytes.
        let maxFileSize: Int

        let blocksSubdirectoryName = "blocks"
    }

#endif // Server
