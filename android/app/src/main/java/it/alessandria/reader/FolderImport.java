package it.alessandria.reader;

import android.content.ContentResolver;
import android.database.Cursor;
import android.net.Uri;
import android.provider.DocumentsContract;
import android.provider.DocumentsContract.Document;
import android.provider.OpenableColumns;
import java.io.*;
import java.util.*;

final class FolderImport {
    private final ContentResolver resolver;
    FolderImport(ContentResolver resolver){this.resolver=resolver;}

    static Uri document(String tree,String id){
        return DocumentsContract.buildDocumentUriUsingTree(Uri.parse(tree),id);
    }

    private Map<String,Object> entry(Uri uri,String name,long size,String relative){
        var m=new HashMap<String,Object>();
        m.put("name",name);m.put("size",size);m.put("uri",uri.toString());m.put("relative",relative);
        return m;
    }
    Map<String,Object> describe(Uri uri) throws IOException {
        try(Cursor c=resolver.query(uri,new String[]{OpenableColumns.DISPLAY_NAME,OpenableColumns.SIZE},null,null,null)){
            if(c==null||!c.moveToFirst())throw new IOException("Cannot read selected document");
            return entry(uri,c.getString(0),c.getLong(1),c.getString(0));
        }
    }
    List<Map<String,Object>> scan(String value)throws IOException{
        Uri tree=Uri.parse(value);
        String root=DocumentsContract.getTreeDocumentId(tree);
        Deque<String[]> queue=new ArrayDeque<>();
        queue.add(new String[]{root,""});
        Set<String> seen=new HashSet<>();
        List<Map<String,Object>> rows=new ArrayList<>();
        String[] columns={Document.COLUMN_DOCUMENT_ID,Document.COLUMN_DISPLAY_NAME,Document.COLUMN_MIME_TYPE,Document.COLUMN_SIZE};
        while(!queue.isEmpty()){
            String[] dir=queue.remove();
            if(!seen.add(dir[0]))continue;
            Uri children=DocumentsContract.buildChildDocumentsUriUsingTree(tree,dir[0]);
            try(Cursor c=resolver.query(children,columns,null,null,null)){
                if(c==null)throw new IOException("Please reconnect the folder");
                while(c.moveToNext()){
                    String id=c.getString(0),name=c.getString(1),relative=dir[1]+name;
                    if(Document.MIME_TYPE_DIR.equals(c.getString(2)))queue.add(new String[]{id,relative+"/"});
                    else if(name!=null)rows.add(entry(document(value,id),name,c.getLong(3),relative));
                }
            }
        }
        return rows;
    }
    void copy(Uri uri,File destination)throws IOException{
        try(InputStream input=resolver.openInputStream(uri);FileOutputStream out=new FileOutputStream(destination)){
            if(input==null)throw new IOException("File unavailable");
            byte[] buf=new byte[65536];
            int n;
            while((n=input.read(buf))>=0)out.write(buf,0,n);
        }catch(IOException error){
            destination.delete();
            throw error;
        }
    }
}
