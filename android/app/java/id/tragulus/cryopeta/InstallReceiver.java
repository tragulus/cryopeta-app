package id.tragulus.cryopeta;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageInstaller;
import android.widget.Toast;

/** Menerima status PackageInstaller: minta konfirmasi pengguna, lalu laporkan hasilnya. */
public class InstallReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context c, Intent i) {
        int st = i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
        if (st == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            Intent confirm = (Intent) i.getParcelableExtra(Intent.EXTRA_INTENT);
            if (confirm != null) {
                confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                try { c.startActivity(confirm); } catch (Exception e) { Toast.makeText(c, "Tidak bisa membuka layar pemasangan", Toast.LENGTH_LONG).show(); }
            }
        } else if (st == PackageInstaller.STATUS_SUCCESS) {
            Toast.makeText(c, "CryoPeta diperbarui", Toast.LENGTH_SHORT).show();
        } else if (st != PackageInstaller.STATUS_FAILURE_ABORTED) {
            String m = i.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
            Toast.makeText(c, "Pembaruan gagal" + (m != null ? ": " + m : ""), Toast.LENGTH_LONG).show();
        }
    }
}
